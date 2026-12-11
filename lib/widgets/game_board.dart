import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/cell_state.dart';
import '../models/puzzle.dart';
import '../providers/game_provider.dart';

/// Where things sit inside the board: clue area on the top and left, grid
/// below and to the right of it. Pure math, so it can be tested directly.
class BoardGeometry {
  const BoardGeometry._({
    required this.n,
    required this.cell,
    required this.gridOrigin,
    required this.size,
    required this.rowClueSlots,
    required this.columnClueSlots,
  });

  /// Width (or height) of one clue number slot, as a fraction of a cell.
  static const clueSlot = 0.6;

  /// Fits the puzzle and its clues inside [available], keeping cells square.
  factory BoardGeometry.fit(Puzzle puzzle, Size available) {
    final n = puzzle.size;
    final rowSlots = puzzle.rowClues.map((c) => c.length).reduce(math.max);
    final colSlots = puzzle.columnClues.map((c) => c.length).reduce(math.max);
    final cell = math.max(
      0.0,
      math.min(
        available.width / (n + rowSlots * clueSlot),
        available.height / (n + colSlots * clueSlot),
      ),
    );
    final origin = Offset(
      rowSlots * clueSlot * cell,
      colSlots * clueSlot * cell,
    );
    return BoardGeometry._(
      n: n,
      cell: cell,
      gridOrigin: origin,
      size: Size(origin.dx + n * cell, origin.dy + n * cell),
      rowClueSlots: rowSlots,
      columnClueSlots: colSlots,
    );
  }

  final int n;
  final double cell;
  final Offset gridOrigin;
  final Size size;
  final int rowClueSlots;
  final int columnClueSlots;

  Offset cellCenter(int row, int col) =>
      gridOrigin + Offset((col + 0.5) * cell, (row + 0.5) * cell);

  /// The cell under [local] (relative to the board), or null if it is outside
  /// the grid.
  ({int row, int col})? cellAt(Offset local) {
    if (cell <= 0) return null;
    final x = (local.dx - gridOrigin.dx) / cell;
    final y = (local.dy - gridOrigin.dy) / cell;
    if (x < 0 || y < 0 || x >= n || y >= n) return null;
    return (row: y.floor(), col: x.floor());
  }
}

/// The Nonogram grid with clues. Handles touch input:
/// tap fills, long-press marks, drag paints a line.
class GameBoard extends StatefulWidget {
  const GameBoard({
    super.key,
    required this.game,
    this.crossOutCompletedClues = true,
  });

  /// Key of the sized box that holds the board, for tests.
  static const boardKey = Key('game-board');

  /// How long a press must stay on one cell to become a mark.
  static const longPressDelay = Duration(milliseconds: 400);

  final GameProvider game;

  /// Whether a finished line's clue is dimmed and struck through. Off for the
  /// worked example in How to Play, which is already solved and whose clues
  /// have to stay readable.
  final bool crossOutCompletedClues;

  @override
  State<GameBoard> createState() => _GameBoardState();
}

class _GameBoardState extends State<GameBoard> {
  BoardGeometry? _geometry;
  int? _pointer;
  ({int row, int col})? _lastCell;
  Timer? _longPress;

  @override
  void dispose() {
    _longPress?.cancel();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    if (_pointer != null) return;
    final cell = _geometry?.cellAt(event.localPosition);
    if (cell == null) return;
    _pointer = event.pointer;
    _lastCell = cell;
    widget.game.beginStroke(cell.row, cell.col);
    _longPress = Timer(
      GameBoard.longPressDelay,
      widget.game.upgradeStrokeToMark,
    );
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final cell = _geometry?.cellAt(event.localPosition);
    if (cell == null || cell == _lastCell) return;
    _lastCell = cell;
    _longPress?.cancel();
    widget.game.continueStroke(cell.row, cell.col);
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _longPress?.cancel();
    _pointer = null;
    _lastCell = null;
    widget.game.endStroke();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry = BoardGeometry.fit(
          widget.game.puzzle,
          constraints.biggest,
        );
        _geometry = geometry;
        return Center(
          child: SizedBox(
            key: GameBoard.boardKey,
            width: geometry.size.width,
            height: geometry.size.height,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: ListenableBuilder(
                listenable: widget.game,
                // The painter is passed as a child so it is not rebuilt on
                // every notification; only the description is refreshed.
                child: CustomPaint(
                  painter: _BoardPainter(
                    game: widget.game,
                    geometry: geometry,
                    scheme: scheme,
                    crossOutCompletedClues: widget.crossOutCompletedClues,
                  ),
                ),
                builder: (context, child) => Semantics(
                  container: true,
                  label: _describeBoard(
                    widget.game,
                    crossOutCompletedClues: widget.crossOutCompletedClues,
                  ),
                  hint: widget.game.isComplete
                      ? null
                      : 'Tap a square to fill it. Long press to mark it as '
                            'empty.',
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// What a screen reader announces for the board. The grid is drawn on a
/// canvas, so without this it would have no description at all.
String _describeBoard(
  GameProvider game, {
  required bool crossOutCompletedClues,
}) {
  final n = game.size;
  var filled = 0;
  var marked = 0;
  var target = 0;
  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      switch (game.cell(r, c)) {
        case CellState.filled:
          filled++;
        case CellState.marked:
          marked++;
        case CellState.empty:
          break;
      }
      if (game.puzzle.solution[r][c]) target++;
    }
  }
  final size = '$n by $n';
  if (game.isComplete) return 'Puzzle grid, $size. Solved.';
  // Only announced when it is also drawn, so the two agree.
  final done = crossOutCompletedClues ? _describeFinishedLines(game) : null;
  return 'Puzzle grid, $size. $filled of $target squares filled, '
      '$marked marked as empty.${done == null ? '' : ' $done'}';
}

/// How many lines have their clue crossed out, or null when none do. The
/// cross-out is drawn, so without this a screen reader would miss it.
String? _describeFinishedLines(GameProvider game) {
  var rows = 0;
  var columns = 0;
  for (var i = 0; i < game.size; i++) {
    if (game.isRowComplete(i)) rows++;
    if (game.isColumnComplete(i)) columns++;
  }
  if (rows == 0 && columns == 0) return null;
  final counted = [
    if (rows > 0) '$rows ${rows == 1 ? 'row' : 'rows'}',
    if (columns > 0) '$columns ${columns == 1 ? 'column' : 'columns'}',
  ];
  return '${counted.join(' and ')} complete.';
}

/// One clue number, laid out in both its pending and its finished form, with
/// the line it belongs to so [_BoardPainter] can pick between them.
typedef _Clue = ({
  TextPainter pending,
  TextPainter done,
  Offset offset,
  bool isRow,
  int line,
});

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.game,
    required this.geometry,
    required this.scheme,
    required this.crossOutCompletedClues,
  }) : super(repaint: game);

  final GameProvider game;
  final BoardGeometry geometry;
  final ColorScheme scheme;
  final bool crossOutCompletedClues;

  List<_Clue>? _clues;

  List<_Clue> _layoutClues() {
    final cell = geometry.cell;
    final origin = geometry.gridOrigin;
    final slot = BoardGeometry.clueSlot * cell;
    final base = TextStyle(fontSize: cell * 0.48, fontWeight: FontWeight.w600);
    final pendingStyle = base.copyWith(color: scheme.onSurface);
    // A finished line is dimmed *and* struck through, so the cue does not
    // rely on colour alone, the same reasoning as the slash on a mistake.
    final doneStyle = base.copyWith(
      color: scheme.onSurfaceVariant,
      decoration: TextDecoration.lineThrough,
      decorationColor: scheme.onSurfaceVariant,
      decorationThickness: 2,
    );

    TextPainter layOut(int value, TextStyle style) => TextPainter(
      text: TextSpan(text: '$value', style: style),
      textDirection: TextDirection.ltr,
    )..layout();

    final labels = <_Clue>[];
    // Both variants of a number are laid out once, up front. A strikethrough
    // does not change text metrics, so they share one offset and finishing a
    // line never moves the clues around.
    void add(
      int value,
      Offset center, {
      required bool isRow,
      required int line,
    }) {
      final pending = layOut(value, pendingStyle);
      labels.add((
        pending: pending,
        done: layOut(value, doneStyle),
        offset: center - Offset(pending.width / 2, pending.height / 2),
        isRow: isRow,
        line: line,
      ));
    }

    final rows = game.puzzle.rowClues;
    for (var r = 0; r < rows.length; r++) {
      final clue = rows[r];
      for (var k = 0; k < clue.length; k++) {
        // The last number sits next to the grid.
        final fromGrid = clue.length - 1 - k;
        add(
          clue[k],
          Offset(
            origin.dx - (fromGrid + 0.5) * slot,
            origin.dy + (r + 0.5) * cell,
          ),
          isRow: true,
          line: r,
        );
      }
    }
    final columns = game.puzzle.columnClues;
    for (var c = 0; c < columns.length; c++) {
      final clue = columns[c];
      for (var k = 0; k < clue.length; k++) {
        final fromGrid = clue.length - 1 - k;
        add(
          clue[k],
          Offset(
            origin.dx + (c + 0.5) * cell,
            origin.dy - (fromGrid + 0.5) * slot,
          ),
          isRow: false,
          line: c,
        );
      }
    }
    return labels;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = geometry.n;
    final cell = geometry.cell;
    final origin = geometry.gridOrigin;
    if (cell <= 0) return;

    final fill = Paint()..color = scheme.primary;
    final wrong = Paint()..color = scheme.error;
    final cross = Paint()
      ..color = scheme.onSurfaceVariant
      ..strokeWidth = math.max(1.5, cell * 0.08)
      ..strokeCap = StrokeCap.round;
    // A mistake also gets a slash, so the cue does not rely on colour alone
    // and still reads for a colour-blind player.
    final slash = Paint()
      ..color = scheme.onError
      ..strokeWidth = math.max(1.5, cell * 0.1)
      ..strokeCap = StrokeCap.round;

    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final rect = Rect.fromLTWH(
          origin.dx + c * cell,
          origin.dy + r * cell,
          cell,
          cell,
        );
        switch (game.cell(r, c)) {
          case CellState.empty:
            break;
          case CellState.filled:
            final mistake = game.isMistake(r, c);
            canvas.drawRect(rect.deflate(1), mistake ? wrong : fill);
            if (mistake) {
              final inset = rect.deflate(cell * 0.3);
              canvas.drawLine(inset.bottomLeft, inset.topRight, slash);
            }
          case CellState.marked:
            final inset = rect.deflate(cell * 0.28);
            canvas.drawLine(inset.topLeft, inset.bottomRight, cross);
            canvas.drawLine(inset.topRight, inset.bottomLeft, cross);
        }
      }
    }

    final thin = Paint()
      ..color = scheme.outlineVariant
      ..strokeWidth = 1;
    final thick = Paint()
      ..color = scheme.outline
      ..strokeWidth = 2;
    final end = n * cell;
    for (var i = 0; i <= n; i++) {
      final paint = (i % 5 == 0 || i == n) ? thick : thin;
      final offset = i * cell;
      canvas.drawLine(
        Offset(origin.dx + offset, origin.dy),
        Offset(origin.dx + offset, origin.dy + end),
        paint,
      );
      canvas.drawLine(
        Offset(origin.dx, origin.dy + offset),
        Offset(origin.dx + end, origin.dy + offset),
        paint,
      );
    }

    // Each line is checked once per frame, not once per clue number.
    final rowDone = [
      for (var r = 0; r < n; r++)
        crossOutCompletedClues && game.isRowComplete(r),
    ];
    final columnDone = [
      for (var c = 0; c < n; c++)
        crossOutCompletedClues && game.isColumnComplete(c),
    ];
    for (final clue in _clues ??= _layoutClues()) {
      final done = clue.isRow ? rowDone[clue.line] : columnDone[clue.line];
      (done ? clue.done : clue.pending).paint(canvas, clue.offset);
    }
  }

  @override
  bool shouldRepaint(_BoardPainter oldDelegate) => true;
}
