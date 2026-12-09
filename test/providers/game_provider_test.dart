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

  test('notifies listeners when a cell changes', () {
    var count = 0;
    game.addListener(() => count++);
    tap(game, 0, 0);
    expect(count, greaterThan(0));
  });
}
