import 'package:flutter/foundation.dart';

import '../models/cell_state.dart';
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
class GameProvider extends ChangeNotifier {
  GameProvider(this.puzzle, {bool showMistakes = true})
    : _cells = List.generate(
        puzzle.size,
        (_) => List.filled(puzzle.size, CellState.empty),
      ) {
    _showMistakes = showMistakes;
  }

  final Puzzle puzzle;
  final List<List<CellState>> _cells;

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

  /// True once the filled cells match the solution. Input is locked after.
  bool get isComplete => _complete;

  /// A filled cell the solution leaves blank. Only reported when
  /// [showMistakes] is on. X marks are never mistakes.
  bool isMistake(int row, int col) =>
      _showMistakes &&
      _cells[row][col] == CellState.filled &&
      !puzzle.solution[row][col];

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
    if (changed) notifyListeners();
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
  }

  void endStroke() {
    if (!_stroking) return;
    _stroking = false;
    _undo.clear();
    if (_matchesSolution()) _complete = true;
    notifyListeners();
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
