import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/cell_state.dart';
import '../models/clues.dart';
import '../models/game_sound.dart';
import '../models/puzzle.dart';

enum _Axis { horizontal, vertical }

/// State and rules for one puzzle being played.
///
/// Input is a "stroke": [beginStroke] on pointer down, [continueStroke] while
/// dragging, [endStroke] on pointer up. A tap is a stroke of one cell.
///
/// - A stroke fills cells ([markMode] false) or marks them with X ([markMode]
///   true). If the first cell already holds that state, the stroke erases
///   instead.
/// - Dragging paints a straight line. The direction locks to row or column
///   once the pointer leaves the first cell.
/// - A drag never overwrites the other state: filling skips marked cells and
///   marking skips filled cells. Only the first cell is always changed.
/// - [upgradeStrokeToMark] turns a fill stroke that has not moved into a mark
///   stroke. The widget calls it on long-press.
///
/// The provider also keeps the play clock. [resumeClock] and [pauseClock]
/// start and stop a one-second timer; [tick] adds one second. The grid can be
/// saved with [gridJson] and restored through the constructor.
class GameProvider extends ChangeNotifier {
  /// [savedGrid] is a value from [gridJson]. It is ignored if it does not fit
  /// this puzzle. [elapsedSeconds] is the time already spent on it.
  GameProvider(
    this.puzzle, {
    bool showMistakes = true,
    String? savedGrid,
    int elapsedSeconds = 0,
  }) : _cells = List.generate(
         puzzle.size,
         (_) => List.filled(puzzle.size, CellState.empty),
       ),
       _elapsed = elapsedSeconds < 0 ? 0 : elapsedSeconds {
    _showMistakes = showMistakes;
    if (savedGrid != null) _restore(savedGrid);
  }

  final Puzzle puzzle;
  final List<List<CellState>> _cells;

  // The puzzle recomputes its clues on every access, and completion is read
  // once per line on every frame, so they are kept here.
  late final List<List<int>> _rowClues = puzzle.rowClues;
  late final List<List<int>> _columnClues = puzzle.columnClues;

  int get size => puzzle.size;

  CellState cell(int row, int col) => _cells[row][col];

  bool _markMode = false;

  /// When true, strokes place X marks instead of fills.
  bool get markMode => _markMode;

  set markMode(bool value) {
    if (_markMode == value) return;
    _markMode = value;
    notifyListeners();
  }

  bool _showMistakes = true;

  /// Whether wrong fills are highlighted (Settings, default on).
  bool get showMistakes => _showMistakes;

  set showMistakes(bool value) {
    if (_showMistakes == value) return;
    _showMistakes = value;
    notifyListeners();
  }

  bool _complete = false;

  /// Called after a stroke that leaves the puzzle unfinished, and every
  /// [checkpointEvery] seconds of play. The screen uses it to save progress.
  VoidCallback? onCheckpoint;

  static const checkpointEvery = 10;

  /// Called when a stroke changes cells, and once when the puzzle is solved.
  void Function(GameSound sound)? onSound;

  GameSound get _strokeSound =>
      _kind == CellState.marked ? GameSound.mark : GameSound.fill;

  // --- clock ----------------------------------------------------------------

  int _elapsed;
  Timer? _timer;

  /// Seconds spent on this puzzle, including earlier sessions.
  int get elapsedSeconds => _elapsed;

  bool get clockRunning => _timer != null;

  /// Starts the clock. Does nothing if it is running or the puzzle is done.
  void resumeClock() {
    if (_timer != null || _complete) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void pauseClock() {
    _timer?.cancel();
    _timer = null;
  }

  /// Adds one second. Public so tests can drive the clock directly.
  void tick() {
    if (_complete) return;
    _elapsed++;
    notifyListeners();
    if (_elapsed % checkpointEvery == 0) onCheckpoint?.call();
  }

  // --- saving ---------------------------------------------------------------

  /// The grid as JSON: one string per row, `0` empty, `1` filled, `2` marked.
  String get gridJson =>
      jsonEncode([for (final row in _cells) row.map((c) => c.index).join()]);

  /// True when no cell has been touched.
  bool get isBlank =>
      _cells.every((row) => row.every((c) => c == CellState.empty));

  void _restore(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is! List || decoded.length != size) return;
      final restored = <List<CellState>>[];
      for (final row in decoded) {
        if (row is! String || row.length != size) return;
        final cells = <CellState>[];
        for (final unit in row.codeUnits) {
          final index = unit - 0x30;
          if (index < 0 || index >= CellState.values.length) return;
          cells.add(CellState.values[index]);
        }
        restored.add(cells);
      }
      for (var r = 0; r < size; r++) {
        _cells[r].setAll(0, restored[r]);
      }
    } on FormatException {
      // Corrupt save: start from a blank grid.
    }
  }

  @override
  void dispose() {
    pauseClock();
    super.dispose();
  }

  /// True once the filled cells match the solution. Input is locked after.
  bool get isComplete => _complete;

  /// A filled cell the solution leaves blank. Only reported when
  /// [showMistakes] is on. X marks are never mistakes.
  bool isMistake(int row, int col) =>
      _showMistakes &&
      _cells[row][col] == CellState.filled &&
      !puzzle.solution[row][col];

  /// True when the runs of filled cells in [row] match its clue, so the clue
  /// can be shown as done. Matching the clue is not proof of a correct line:
  /// a single "1" matches wherever it sits, and such a line stops matching
  /// again once the player corrects it.
  bool isRowComplete(int row) => _lineDone([
    for (var c = 0; c < size; c++) _cells[row][c],
  ], _rowClues[row]);

  /// The column counterpart of [isRowComplete].
  bool isColumnComplete(int col) => _lineDone([
    for (var r = 0; r < size; r++) _cells[r][col],
  ], _columnClues[col]);

  /// Whether [line] satisfies [clue]. X marks are ignored, as they are for
  /// [isComplete], with one exception: a line the picture leaves empty
  /// (clue `[0]`) counts only once every cell carries an X. Without that it
  /// would be done before the player had touched it.
  static bool _lineDone(List<CellState> line, List<int> clue) {
    if (clue.length == 1 && clue.first == 0) {
      return line.every((c) => c == CellState.marked);
    }
    return listEquals(
      computeLineClue([for (final c in line) c == CellState.filled]),
      clue,
    );
  }

  // --- stroke state ---------------------------------------------------------

  bool _stroking = false;
  CellState _kind = CellState.filled;
  CellState _target = CellState.filled;
  int _startRow = 0;
  int _startCol = 0;
  int _lastRow = 0;
  int _lastCol = 0;
  _Axis? _axis;
  final Map<int, CellState> _undo = {};

  bool _inBounds(int row, int col) =>
      row >= 0 && col >= 0 && row < size && col < size;

  void beginStroke(int row, int col) {
    if (_complete || _stroking || !_inBounds(row, col)) return;
    _stroking = true;
    _kind = _markMode ? CellState.marked : CellState.filled;
    _startRow = _lastRow = row;
    _startCol = _lastCol = col;
    _axis = null;
    _undo.clear();
    _target = _cells[row][col] == _kind ? CellState.empty : _kind;
    _set(row, col, _target);
    notifyListeners();
    onSound?.call(_strokeSound);
  }

  void continueStroke(int row, int col) {
    if (!_stroking || !_inBounds(row, col)) return;
    if (_axis == null) {
      if (row == _startRow && col == _startCol) return;
      _axis = (row - _startRow).abs() >= (col - _startCol).abs()
          ? _Axis.vertical
          : _Axis.horizontal;
    }
    final targetRow = _axis == _Axis.vertical ? row : _startRow;
    final targetCol = _axis == _Axis.horizontal ? col : _startCol;

    var changed = false;
    while (_lastRow != targetRow || _lastCol != targetCol) {
      if (_lastRow != targetRow) {
        _lastRow += targetRow > _lastRow ? 1 : -1;
      } else {
        _lastCol += targetCol > _lastCol ? 1 : -1;
      }
      changed |= _paint(_lastRow, _lastCol);
    }
    if (changed) {
      notifyListeners();
      onSound?.call(_strokeSound);
    }
  }

  /// Converts a fill stroke that has not left its first cell into a mark
  /// stroke, undoing the fill. Does nothing otherwise.
  void upgradeStrokeToMark() {
    if (!_stroking || _kind == CellState.marked || _axis != null) return;
    _undo.forEach((index, previous) {
      _cells[index ~/ size][index % size] = previous;
    });
    _undo.clear();
    _kind = CellState.marked;
    _target = _cells[_startRow][_startCol] == _kind
        ? CellState.empty
        : CellState.marked;
    _set(_startRow, _startCol, _target);
    notifyListeners();
    onSound?.call(GameSound.mark);
  }

  void endStroke() {
    if (!_stroking) return;
    _stroking = false;
    _undo.clear();
    if (_matchesSolution()) {
      _complete = true;
      pauseClock();
    }
    notifyListeners();
    if (_complete) {
      onSound?.call(GameSound.win);
    } else {
      onCheckpoint?.call();
    }
  }

  // --- helpers ----------------------------------------------------------------

  void _set(int row, int col, CellState value) {
    _undo.putIfAbsent(row * size + col, () => _cells[row][col]);
    _cells[row][col] = value;
  }

  /// Applies the stroke to a cell after the first. Returns true if it changed.
  bool _paint(int row, int col) {
    final current = _cells[row][col];
    if (_target == CellState.empty) {
      if (current != _kind) return false;
    } else if (current != CellState.empty) {
      return false;
    }
    _set(row, col, _target);
    return true;
  }

  bool _matchesSolution() {
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        if ((_cells[r][c] == CellState.filled) != puzzle.solution[r][c]) {
          return false;
        }
      }
    }
    return true;
  }
}
