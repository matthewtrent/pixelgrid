import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelgrid/models/cell_state.dart';
import 'package:pixelgrid/models/puzzle.dart';
import 'package:pixelgrid/models/time_format.dart';
import 'package:pixelgrid/providers/game_provider.dart';

List<bool> line(String s) => [for (final c in s.split('')) c == '1'];

Puzzle puzzle() => Puzzle(
  id: 't',
  name: 'Test',
  creator: 'Matthew',
  solution: [line('10'), line('01')],
);

void tap(GameProvider g, int r, int c) {
  g.beginStroke(r, c);
  g.endStroke();
}

void main() {
  group('formatClock', () {
    test('formats as h:mm:ss', () {
      expect(formatClock(0), '0:00:00');
      expect(formatClock(65), '0:01:05');
      expect(formatClock(3600), '1:00:00');
      expect(formatClock(3 * 3600 + 25 * 60 + 9), '3:25:09');
    });

    test('negative is zero', () => expect(formatClock(-4), '0:00:00'));
  });

  group('clock', () {
    test('counts seconds only while running', () {
      fakeAsync((async) {
        final game = GameProvider(puzzle());
        game.resumeClock();
        async.elapse(const Duration(seconds: 3));
        expect(game.elapsedSeconds, 3);

        game.pauseClock();
        async.elapse(const Duration(seconds: 10));
        expect(game.elapsedSeconds, 3);
        expect(game.clockRunning, isFalse);

        game.resumeClock();
        async.elapse(const Duration(seconds: 2));
        expect(game.elapsedSeconds, 5);
        game.dispose();
      });
    });

    test('resumeClock twice does not double count', () {
      fakeAsync((async) {
        final game = GameProvider(puzzle());
        game.resumeClock();
        game.resumeClock();
        async.elapse(const Duration(seconds: 4));
        expect(game.elapsedSeconds, 4);
        game.dispose();
      });
    });

    test('continues from saved time', () {
      fakeAsync((async) {
        final game = GameProvider(puzzle(), elapsedSeconds: 100);
        game.resumeClock();
        async.elapse(const Duration(seconds: 1));
        expect(game.elapsedSeconds, 101);
        game.dispose();
      });
    });

    test('stops when the puzzle is completed and will not restart', () {
      fakeAsync((async) {
        final game = GameProvider(puzzle());
        game.resumeClock();
        async.elapse(const Duration(seconds: 2));
        tap(game, 0, 0);
        tap(game, 1, 1);
        expect(game.isComplete, isTrue);
        expect(game.clockRunning, isFalse);

        game.resumeClock();
        async.elapse(const Duration(seconds: 5));
        expect(game.elapsedSeconds, 2);
        game.dispose();
      });
    });

    test('dispose cancels the timer', () {
      fakeAsync((async) {
        final game = GameProvider(puzzle());
        game.resumeClock();
        game.dispose();
        expect(async.pendingTimers, isEmpty);
      });
    });
  });

  group('checkpoints', () {
    test('fire after an unfinished stroke but not after the winning one', () {
      final game = GameProvider(puzzle());
      var count = 0;
      game.onCheckpoint = () => count++;
      tap(game, 0, 0);
      expect(count, 1);
      tap(game, 1, 1); // completes
      expect(count, 1);
    });

    test('fire every checkpointEvery seconds', () {
      final game = GameProvider(puzzle());
      var count = 0;
      game.onCheckpoint = () => count++;
      for (var i = 0; i < GameProvider.checkpointEvery * 2 + 3; i++) {
        game.tick();
      }
      expect(count, 2);
    });
  });

  group('save and restore', () {
    test('gridJson round trips every cell state', () {
      final game = GameProvider(puzzle());
      tap(game, 0, 1);
      game.markMode = true;
      tap(game, 1, 0);
      expect(game.gridJson, '["01","20"]');

      final restored = GameProvider(puzzle(), savedGrid: game.gridJson);
      expect(restored.cell(0, 0), CellState.empty);
      expect(restored.cell(0, 1), CellState.filled);
      expect(restored.cell(1, 0), CellState.marked);
      expect(restored.isBlank, isFalse);
    });

    test('a corrupt or mismatched save starts blank', () {
      for (final bad in [
        'not json',
        '{}',
        '["01"]',
        '["01","011"]',
        '["01","09"]',
        '[1, 2]',
      ]) {
        final game = GameProvider(puzzle(), savedGrid: bad);
        expect(game.isBlank, isTrue, reason: bad);
      }
    });

    test('a negative saved time becomes zero', () {
      expect(GameProvider(puzzle(), elapsedSeconds: -3).elapsedSeconds, 0);
    });

    test('isBlank is true only for an untouched grid', () {
      final game = GameProvider(puzzle());
      expect(game.isBlank, isTrue);
      tap(game, 0, 0);
      expect(game.isBlank, isFalse);
      tap(game, 0, 0);
      expect(game.isBlank, isTrue);
    });
  });
}
