import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/models/cell_state.dart';
import 'package:pixelgrid/models/puzzle.dart';
import 'package:pixelgrid/providers/game_provider.dart';
import 'package:pixelgrid/widgets/game_board.dart';

List<bool> line(String s) => [for (final c in s.split('')) c == '1'];

Puzzle puzzle() => Puzzle(
  id: 't',
  name: 'Test',
  creator: 'Matthew',
  solution: [
    line('11100'),
    line('01000'),
    line('00000'),
    line('00001'),
    line('00001'),
  ],
);

void main() {
  group('BoardGeometry', () {
    test('cells are square and the board fits the available space', () {
      final g = BoardGeometry.fit(puzzle(), const Size(400, 600));
      expect(g.size.width, lessThanOrEqualTo(400));
      expect(g.size.height, lessThanOrEqualTo(600));
      expect(g.cell, greaterThan(0));
    });

    test('is limited by the smaller dimension', () {
      final wide = BoardGeometry.fit(puzzle(), const Size(1000, 200));
      final tall = BoardGeometry.fit(puzzle(), const Size(200, 1000));
      expect(wide.size.height, closeTo(200, 0.001));
      expect(tall.size.width, closeTo(200, 0.001));
    });

    test('reserves room for the longest clues', () {
      final g = BoardGeometry.fit(puzzle(), const Size(400, 400));
      // Row 0 has one clue, column 4 has one run; the longest is 1 slot.
      expect(g.rowClueSlots, 1);
      expect(g.columnClueSlots, 1);
      expect(g.gridOrigin.dx, closeTo(BoardGeometry.clueSlot * g.cell, 0.001));
    });

    test('cellAt maps points to cells and rejects the clue area', () {
      final g = BoardGeometry.fit(puzzle(), const Size(400, 400));
      for (var r = 0; r < 5; r++) {
        for (var c = 0; c < 5; c++) {
          expect(g.cellAt(g.cellCenter(r, c)), (row: r, col: c));
        }
      }
      expect(g.cellAt(const Offset(1, 1)), isNull);
      expect(g.cellAt(Offset(g.size.width + 1, g.gridOrigin.dy + 1)), isNull);
    });

    test('handles zero space without throwing', () {
      final g = BoardGeometry.fit(puzzle(), Size.zero);
      expect(g.cellAt(Offset.zero), isNull);
    });
  });

  group('GameBoard gestures', () {
    late GameProvider game;

    Future<BoardGeometry> pump(WidgetTester tester) async {
      game = GameProvider(puzzle());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                height: 400,
                child: GameBoard(game: game),
              ),
            ),
          ),
        ),
      );
      final box = tester.getSize(find.byKey(GameBoard.boardKey));
      return BoardGeometry.fit(puzzle(), box);
    }

    Offset at(WidgetTester tester, BoardGeometry g, int r, int c) =>
        tester.getTopLeft(find.byKey(GameBoard.boardKey)) + g.cellCenter(r, c);

    testWidgets('tap fills a cell, tapping again empties it', (tester) async {
      final g = await pump(tester);
      await tester.tapAt(at(tester, g, 2, 3));
      expect(game.cell(2, 3), CellState.filled);
      await tester.tapAt(at(tester, g, 2, 3));
      expect(game.cell(2, 3), CellState.empty);
    });

    testWidgets('tap on the clue area does nothing', (tester) async {
      final g = await pump(tester);
      await tester.tapAt(
        tester.getTopLeft(find.byKey(GameBoard.boardKey)) + const Offset(2, 2),
      );
      for (var r = 0; r < 5; r++) {
        for (var c = 0; c < 5; c++) {
          expect(game.cell(r, c), CellState.empty, reason: '$r,$c');
        }
      }
      expect(g.cell, greaterThan(0));
    });

    testWidgets('long press marks a cell and does not leave a fill', (
      tester,
    ) async {
      final g = await pump(tester);
      await tester.longPressAt(at(tester, g, 1, 1));
      expect(game.cell(1, 1), CellState.marked);
    });

    testWidgets('drag paints a row', (tester) async {
      final g = await pump(tester);
      final gesture = await tester.startGesture(at(tester, g, 3, 0));
      await gesture.moveTo(at(tester, g, 3, 2));
      await gesture.moveTo(at(tester, g, 3, 3));
      await gesture.up();
      await tester.pump();
      expect(
        [for (var c = 0; c < 5; c++) game.cell(3, c)],
        [
          CellState.filled,
          CellState.filled,
          CellState.filled,
          CellState.filled,
          CellState.empty,
        ],
      );
    });

    testWidgets('a drag does not turn into a long press', (tester) async {
      final g = await pump(tester);
      final gesture = await tester.startGesture(at(tester, g, 3, 0));
      await gesture.moveTo(at(tester, g, 3, 1));
      await tester.pump(GameBoard.longPressDelay * 2);
      await gesture.up();
      await tester.pump();
      expect(game.cell(3, 0), CellState.filled);
      expect(game.cell(3, 1), CellState.filled);
    });

    testWidgets('mark mode tap places an X', (tester) async {
      final g = await pump(tester);
      game.markMode = true;
      await tester.tapAt(at(tester, g, 0, 4));
      expect(game.cell(0, 4), CellState.marked);
    });

    testWidgets('a second finger is ignored while one is down', (tester) async {
      final g = await pump(tester);
      final first = await tester.startGesture(at(tester, g, 0, 0), pointer: 1);
      final second = await tester.startGesture(at(tester, g, 4, 4), pointer: 2);
      await second.up();
      await first.up();
      await tester.pump();
      expect(game.cell(0, 0), CellState.filled);
      expect(game.cell(4, 4), CellState.empty);
    });

    testWidgets('paints without errors for every cell state', (tester) async {
      final g = await pump(tester);
      await tester.tapAt(at(tester, g, 0, 0)); // correct fill
      await tester.tapAt(at(tester, g, 2, 2)); // wrong fill (mistake)
      game.markMode = true;
      await tester.tapAt(at(tester, g, 4, 0)); // X
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('paints struck-out clues for finished lines', (tester) async {
      final g = await pump(tester);
      // Row 0's clue is [3]: drag it in one go.
      final gesture = await tester.startGesture(at(tester, g, 0, 0));
      await gesture.moveTo(at(tester, g, 0, 1));
      await gesture.moveTo(at(tester, g, 0, 2));
      await gesture.up();
      await tester.pump();
      expect(game.isRowComplete(0), isTrue);

      // Row 2's clue is [0], so it needs an X in every cell.
      game.markMode = true;
      for (var c = 0; c < 5; c++) {
        await tester.tapAt(at(tester, g, 2, c));
      }
      await tester.pump();
      expect(game.isRowComplete(2), isTrue);
      expect(game.isColumnComplete(0), isTrue); // clue [1], filled at row 0
      expect(game.isColumnComplete(4), isFalse); // clue [2], still empty
      expect(tester.takeException(), isNull);

      // Erasing a cell brings the clue back.
      game.markMode = false;
      await tester.tapAt(at(tester, g, 0, 1));
      await tester.pump();
      expect(game.isRowComplete(0), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('announces finished lines to a screen reader', (tester) async {
      final g = await pump(tester);
      final semantics = tester.ensureSemantics();

      expect(
        find.bySemanticsLabel(RegExp('squares filled')),
        findsOneWidget,
        reason: 'the board is described even with nothing done',
      );
      expect(find.bySemanticsLabel(RegExp('complete')), findsNothing);

      await tester.tapAt(at(tester, g, 3, 4)); // row 3's clue is [1]
      await tester.pump();
      expect(
        find.bySemanticsLabel(RegExp(r'1 row complete\.')),
        findsOneWidget,
      );

      await tester.tapAt(at(tester, g, 4, 4)); // finishes column 4's [2] too
      await tester.pump();
      expect(
        find.bySemanticsLabel(RegExp(r'2 rows and 1 column complete\.')),
        findsOneWidget,
      );
      semantics.dispose();
    });

    // The clues are canvas text, so this is the only way to show that
    // finishing a line really reaches the pixels. It would fail if the clue
    // painters were cached in one style again, as they once were.
    testWidgets('a finished row repaints its clue strip', (tester) async {
      const boundary = Key('clue-pixels');
      final game = GameProvider(puzzle());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: boundary,
                child: SizedBox(
                  width: 400,
                  height: 400,
                  child: GameBoard(game: game),
                ),
              ),
            ),
          ),
        ),
      );

      Future<ByteData> pixels() async {
        final render = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(boundary),
        );
        late ByteData data;
        await tester.runAsync(() async {
          final image = await render.toImage();
          data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          image.dispose();
        });
        return data;
      }

      final before = await pixels();
      game.beginStroke(0, 0); // row 0's clue is [3]
      game.continueStroke(0, 2);
      game.endStroke();
      await tester.pump();
      expect(game.isRowComplete(0), isTrue);
      final after = await pixels();

      // Compare only the clue strip left of the grid, in row 0's band.
      final g = BoardGeometry.fit(puzzle(), const Size(400, 400));
      final origin =
          tester.getTopLeft(find.byKey(GameBoard.boardKey)) -
          tester.getTopLeft(find.byKey(boundary));
      final width = tester.getSize(find.byKey(boundary)).width.round();
      var inspected = 0;
      var changed = 0;
      for (
        var y = (origin.dy + g.gridOrigin.dy).round();
        y < (origin.dy + g.gridOrigin.dy + g.cell).round();
        y++
      ) {
        for (
          var x = origin.dx.round();
          x < (origin.dx + g.gridOrigin.dx).round();
          x++
        ) {
          final i = (y * width + x) * 4;
          inspected++;
          if (before.getUint32(i) != after.getUint32(i)) changed++;
        }
      }
      expect(inspected, greaterThan(0));
      expect(changed, greaterThan(0));
    });
  });
}
