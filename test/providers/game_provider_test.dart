import 'package:flutter_test/flutter_test.dart';
import 'package:pixelgrid/models/cell_state.dart';
import 'package:pixelgrid/models/puzzle.dart';
import 'package:pixelgrid/providers/game_provider.dart';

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

const e = CellState.empty;
const f = CellState.filled;
const m = CellState.marked;

List<CellState> row(GameProvider g, int r) => [
  for (var c = 0; c < g.size; c++) g.cell(r, c),
];

void tap(GameProvider g, int r, int c) {
  g.beginStroke(r, c);
  g.endStroke();
}

void main() {
  late GameProvider game;
  setUp(() => game = GameProvider(puzzle()));

  test('starts empty and incomplete', () {
    for (var r = 0; r < 5; r++) {
      expect(row(game, r), [e, e, e, e, e]);
    }
    expect(game.isComplete, isFalse);
  });

  group('tap', () {
    test('fills an empty cell, second tap empties it', () {
      tap(game, 2, 2);
      expect(game.cell(2, 2), f);
      tap(game, 2, 2);
      expect(game.cell(2, 2), e);
    });

    test('in mark mode places and removes an X', () {
      game.markMode = true;
      tap(game, 2, 2);
      expect(game.cell(2, 2), m);
      tap(game, 2, 2);
      expect(game.cell(2, 2), e);
    });

    test('fill tap on a marked cell fills it', () {
      game.markMode = true;
      tap(game, 2, 2);
      game.markMode = false;
      tap(game, 2, 2);
      expect(game.cell(2, 2), f);
    });

    test('out of bounds is ignored', () {
      tap(game, -1, 0);
      tap(game, 0, 5);
      expect(row(game, 0), [e, e, e, e, e]);
    });
  });

  group('drag', () {
    test('paints a range along a row', () {
      game.beginStroke(2, 0);
      game.continueStroke(2, 1);
      game.continueStroke(2, 3);
      game.endStroke();
      expect(row(game, 2), [f, f, f, f, e]);
    });

    test('does not skip cells when the pointer jumps', () {
      game.beginStroke(0, 0);
      game.continueStroke(0, 4);
      game.endStroke();
      expect(row(game, 0), [f, f, f, f, f]);
    });

    test('locks to the dominant axis, so no diagonals', () {
      game.beginStroke(1, 0);
      game.continueStroke(2, 3); // mostly horizontal
      game.continueStroke(4, 3); // still locked to row 1
      game.endStroke();
      expect(row(game, 1), [f, f, f, f, e]);
      expect(row(game, 2), [e, e, e, e, e]);
      expect(row(game, 4), [e, e, e, e, e]);
    });

    test('vertical drag paints a column', () {
      game.beginStroke(0, 4);
      game.continueStroke(3, 3); // mostly vertical
      game.endStroke();
      expect([for (var r = 0; r < 5; r++) game.cell(r, 4)], [f, f, f, f, e]);
    });

    test('dragging back shortens nothing already painted', () {
      game.beginStroke(2, 0);
      game.continueStroke(2, 3);
      game.continueStroke(2, 1);
      game.endStroke();
      expect(row(game, 2), [f, f, f, f, e]);
    });

    test('starting on a filled cell erases filled cells along the way', () {
      game.beginStroke(2, 0);
      game.continueStroke(2, 4);
      game.endStroke();
      game.beginStroke(2, 1);
      game.continueStroke(2, 3);
      game.endStroke();
      expect(row(game, 2), [f, e, e, e, f]);
    });

    test('a fill drag leaves X marks alone', () {
      game.markMode = true;
      tap(game, 2, 2);
      game.markMode = false;
      game.beginStroke(2, 0);
      game.continueStroke(2, 4);
      game.endStroke();
      expect(row(game, 2), [f, f, m, f, f]);
    });

    test('a mark drag leaves fills alone', () {
      tap(game, 2, 2);
      game.markMode = true;
      game.beginStroke(2, 0);
      game.continueStroke(2, 4);
      game.endStroke();
      expect(row(game, 2), [m, m, f, m, m]);
    });

    test('an erase drag only erases its own kind', () {
      game.markMode = true;
      game.beginStroke(2, 0);
      game.continueStroke(2, 1);
      game.endStroke();
      game.markMode = false;
      tap(game, 2, 2);
      game.markMode = true;
      game.beginStroke(2, 0); // erase marks
      game.continueStroke(2, 3);
      game.endStroke();
      expect(row(game, 2), [e, e, f, e, e]);
    });
  });

  group('long press', () {
    test('turns an unmoved fill into a mark', () {
      game.beginStroke(2, 2);
      expect(game.cell(2, 2), f);
      game.upgradeStrokeToMark();
      game.endStroke();
      expect(game.cell(2, 2), m);
    });

    test('after upgrading, dragging paints marks', () {
      game.beginStroke(2, 0);
      game.upgradeStrokeToMark();
      game.continueStroke(2, 2);
      game.endStroke();
      expect(row(game, 2), [m, m, m, e, e]);
    });

    test('on a marked cell removes the mark', () {
      game.markMode = true;
      tap(game, 2, 2);
      game.markMode = false;
      game.beginStroke(2, 2);
      game.upgradeStrokeToMark();
      game.endStroke();
      expect(game.cell(2, 2), e);
    });

    test('does nothing after the stroke has moved', () {
      game.beginStroke(2, 0);
      game.continueStroke(2, 1);
      game.upgradeStrokeToMark();
      game.endStroke();
      expect(row(game, 2), [f, f, e, e, e]);
    });

    test('does nothing outside a stroke', () {
      game.upgradeStrokeToMark();
      expect(row(game, 2), [e, e, e, e, e]);
    });
  });

  group('win detection', () {
    void fillSolution(GameProvider g) {
      for (var r = 0; r < 5; r++) {
        for (var c = 0; c < 5; c++) {
          if (g.puzzle.solution[r][c]) tap(g, r, c);
        }
      }
    }

    test('completes when filled cells match the solution', () {
      fillSolution(game);
      expect(game.isComplete, isTrue);
    });

    test('a missing cell keeps it incomplete', () {
      final almost = GameProvider(puzzle());
      for (var r = 0; r < 5; r++) {
        for (var c = 0; c < 5; c++) {
          if (almost.puzzle.solution[r][c] && !(r == 4 && c == 4)) {
            tap(almost, r, c);
          }
        }
      }
      expect(almost.isComplete, isFalse);
    });

    test('an extra fill keeps it incomplete', () {
      tap(game, 2, 2);
      for (var r = 0; r < 5; r++) {
        for (var c = 0; c < 5; c++) {
          if (game.puzzle.solution[r][c]) tap(game, r, c);
        }
      }
      expect(game.isComplete, isFalse);
      tap(game, 2, 2); // remove the extra fill
      expect(game.isComplete, isTrue);
    });

    test('X marks do not affect completion', () {
      game.markMode = true;
      tap(game, 2, 2);
      tap(game, 4, 0);
      game.markMode = false;
      fillSolution(game);
      expect(game.isComplete, isTrue);
    });

    test('is checked when the stroke ends, not mid-stroke', () {
      for (var r = 0; r < 5; r++) {
        for (var c = 0; c < 5; c++) {
          if (game.puzzle.solution[r][c] && !(r == 4 && c == 4)) {
            tap(game, r, c);
          }
        }
      }
      game.beginStroke(4, 4); // fills the last missing cell
      expect(game.isComplete, isFalse);
      game.endStroke();
      expect(game.isComplete, isTrue);
    });

    test('input is ignored once complete', () {
      fillSolution(game);
      tap(game, 2, 2);
      game.beginStroke(0, 0);
      game.endStroke();
      expect(game.cell(2, 2), e);
      expect(game.cell(0, 0), f);
      expect(game.isComplete, isTrue);
    });
  });

  group('mistakes', () {
    test('a wrong fill is a mistake', () {
      tap(game, 2, 2);
      expect(game.isMistake(2, 2), isTrue);
    });

    test('a correct fill is not', () {
      tap(game, 0, 0);
      expect(game.isMistake(0, 0), isFalse);
    });

    test('an X mark is never a mistake, even on a solution cell', () {
      game.markMode = true;
      tap(game, 0, 0);
      tap(game, 2, 2);
      expect(game.isMistake(0, 0), isFalse);
      expect(game.isMistake(2, 2), isFalse);
    });

    test('an empty cell is not', () => expect(game.isMistake(2, 2), isFalse));

    test('the setting turns highlighting off', () {
      tap(game, 2, 2);
      game.showMistakes = false;
      expect(game.isMistake(2, 2), isFalse);
      game.showMistakes = true;
      expect(game.isMistake(2, 2), isTrue);
    });

    test(
      'showMistakes defaults to on',
      () => expect(game.showMistakes, isTrue),
    );
  });

  // Clues of the test puzzle:
  //   rows    0:[3] 1:[1] 2:[0] 3:[1] 4:[1]
  //   columns 0:[1] 1:[2] 2:[1] 3:[0] 4:[2]
  group('line completion', () {
    void fill(GameProvider g, int r, List<int> columns) {
      for (final c in columns) {
        tap(g, r, c);
      }
    }

    test('a blank line is not complete', () {
      for (var i = 0; i < 5; i++) {
        expect(game.isRowComplete(i), isFalse, reason: 'row $i');
        expect(game.isColumnComplete(i), isFalse, reason: 'column $i');
      }
    });

    test('a run matching the clue completes the row', () {
      fill(game, 0, [0, 1, 2]); // row 0 clue is [3]
      expect(game.isRowComplete(0), isTrue);
    });

    test('a matching run in the wrong place still completes the row', () {
      // The rule is a clue match, not a solution match: row 0's [3] is
      // satisfied by any run of three, so a shifted run reads as done and
      // only un-sticks when the player corrects it.
      fill(game, 0, [2, 3, 4]);
      expect(game.isRowComplete(0), isTrue);
      expect(game.puzzle.solution[0][3], isFalse);
    });

    test('a partial run is not complete', () {
      fill(game, 0, [0, 1]);
      expect(game.isRowComplete(0), isFalse);
    });

    test('too long a run is not complete', () {
      fill(game, 0, [0, 1, 2, 3]);
      expect(game.isRowComplete(0), isFalse);
    });

    test('split runs are not complete when the clue is one run', () {
      fill(game, 0, [0, 1, 3]); // [2, 1] against a clue of [3]
      expect(game.isRowComplete(0), isFalse);
    });

    test('erasing a cell un-completes the row', () {
      fill(game, 0, [0, 1, 2]);
      expect(game.isRowComplete(0), isTrue);
      tap(game, 0, 1); // erase the middle
      expect(game.isRowComplete(0), isFalse);
    });

    test('X marks neither complete nor block a line with a clue', () {
      game.markMode = true;
      fill(game, 1, [0, 2, 3, 4]); // every cell row 1 leaves blank
      game.markMode = false;
      expect(game.isRowComplete(1), isFalse);
      tap(game, 1, 1); // row 1 clue is [1]
      expect(game.isRowComplete(1), isTrue);
      expect(row(game, 1), [m, f, m, m, m]);
    });

    test('a zero clue needs every cell marked, not just left blank', () {
      expect(game.isRowComplete(2), isFalse); // row 2 clue is [0]
      game.markMode = true;
      fill(game, 2, [0, 1, 2, 3]);
      expect(game.isRowComplete(2), isFalse, reason: 'one cell still empty');
      tap(game, 2, 4);
      expect(game.isRowComplete(2), isTrue);
    });

    test('a zero clue un-completes when a mark is removed', () {
      game.markMode = true;
      fill(game, 2, [0, 1, 2, 3, 4]);
      expect(game.isRowComplete(2), isTrue);
      tap(game, 2, 0); // removes the mark
      expect(game.isRowComplete(2), isFalse);
    });

    test('a filled cell never completes a zero clue', () {
      game.markMode = true;
      fill(game, 2, [0, 1, 2, 3]);
      game.markMode = false;
      tap(game, 2, 4);
      expect(game.isRowComplete(2), isFalse);
    });

    test('columns match their own clues', () {
      tap(game, 0, 0); // column 0 clue is [1]
      expect(game.isColumnComplete(0), isTrue);
      expect(game.isColumnComplete(1), isFalse);
      tap(game, 1, 1); // column 1 clue is [2], one cell so far
      expect(game.isColumnComplete(1), isFalse);
      tap(game, 0, 1);
      expect(game.isColumnComplete(1), isTrue);
    });

    test('a zero-clue column needs every cell marked', () {
      expect(game.isColumnComplete(3), isFalse); // column 3 clue is [0]
      game.markMode = true;
      for (var r = 0; r < 5; r++) {
        tap(game, r, 3);
      }
      expect(game.isColumnComplete(3), isTrue);
    });

    test('completion updates mid-stroke, before the stroke ends', () {
      // Unlike win detection, the cue must follow the player's finger.
      tap(game, 0, 0);
      game.beginStroke(0, 1);
      game.continueStroke(0, 2);
      expect(game.isRowComplete(0), isTrue);
      expect(game.isComplete, isFalse);
      game.endStroke();
    });

    test('a restored grid reports its completed lines', () {
      final restored = GameProvider(
        puzzle(),
        savedGrid: '["11100","00000","22222","00000","00000"]',
      );
      expect(restored.isRowComplete(0), isTrue);
      expect(restored.isRowComplete(1), isFalse);
      expect(restored.isRowComplete(2), isTrue);
      expect(restored.isColumnComplete(0), isTrue);
      expect(restored.isColumnComplete(1), isFalse);
    });

    test('a solved puzzle has every line complete', () {
      for (var r = 0; r < 5; r++) {
        for (var c = 0; c < 5; c++) {
          if (game.puzzle.solution[r][c]) tap(game, r, c);
        }
      }
      expect(game.isComplete, isTrue);
      for (var i = 0; i < 5; i++) {
        // Row 2 and column 3 are blank lines with no marks, so they stay
        // open even though the picture is finished.
        final blankLine = i == 2;
        expect(
          game.isRowComplete(i),
          blankLine ? isFalse : isTrue,
          reason: 'row $i',
        );
        expect(
          game.isColumnComplete(i),
          i == 3 ? isFalse : isTrue,
          reason: 'column $i',
        );
      }
    });
  });

  test('notifies listeners when a cell changes', () {
    var count = 0;
    game.addListener(() => count++);
    tap(game, 0, 0);
    expect(count, greaterThan(0));
  });
}
