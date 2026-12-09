import 'package:flutter_test/flutter_test.dart';
import 'package:pixelgrid/models/puzzle_progress.dart';
import 'package:pixelgrid/providers/progress_provider.dart';
import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/services/progress_dao.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase database;
  late ProgressDao dao;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    dao = database.progress;
  });

  tearDown(() => database.close());

  Future<void> save(
    String id, {
    String grid = '["10000"]',
    int elapsed = 5,
    int now = 1000,
    int played = 0,
  }) => dao.saveInProgress(
    puzzleId: id,
    size: 5,
    gridJson: grid,
    elapsedSeconds: elapsed,
    nowMs: now,
    playedSeconds: played,
  );

  Future<void> complete(
    String id, {
    required int elapsed,
    int now = 2000,
    int played = 0,
  }) => dao.complete(
    puzzleId: id,
    size: 5,
    elapsedSeconds: elapsed,
    nowMs: now,
    playedSeconds: played,
  );

  group('saveInProgress', () {
    test('round trip', () async {
      await save('a', grid: '["12000"]', elapsed: 42, now: 1234);
      final row = await dao.get('a');
      expect(row!.state, ProgressState.inProgress);
      expect(row.size, 5);
      expect(row.gridJson, '["12000"]');
      expect(row.elapsedSeconds, 42);
      expect(row.lastPlayedAt, 1234);
      expect(row.bestSeconds, isNull);
      expect(row.completedAt, isNull);
    });

    test('overwrites an earlier save', () async {
      await save('a', grid: '["1"]', elapsed: 5, now: 1);
      await save('a', grid: '["2"]', elapsed: 9, now: 2);
      final row = (await dao.get('a'))!;
      expect(row.gridJson, '["2"]');
      expect(row.elapsedSeconds, 9);
      expect(row.lastPlayedAt, 2);
      expect((await dao.all()).length, 1);
    });

    test('never overwrites a completed row', () async {
      await complete('a', elapsed: 30);
      await save('a', grid: '["1"]', elapsed: 3, now: 9999);
      final row = (await dao.get('a'))!;
      expect(row.state, ProgressState.completed);
      expect(row.gridJson, isNull);
      expect(row.bestSeconds, 30);
      expect(row.lastPlayedAt, 2000);
    });
  });

  group('complete', () {
    test('first completion sets the best time', () async {
      await save('a', elapsed: 10);
      await complete('a', elapsed: 50, now: 777);
      final row = (await dao.get('a'))!;
      expect(row.state, ProgressState.completed);
      expect(row.bestSeconds, 50);
      expect(row.elapsedSeconds, 50);
      expect(row.completedAt, 777);
      expect(row.gridJson, isNull);
    });

    test('works without an earlier in-progress row', () async {
      await complete('a', elapsed: 20);
      expect((await dao.get('a'))!.bestSeconds, 20);
    });

    test('a faster replay updates the best time', () async {
      await complete('a', elapsed: 50);
      await complete('a', elapsed: 40);
      expect((await dao.get('a'))!.bestSeconds, 40);
    });

    test('a slower replay keeps the best time', () async {
      await complete('a', elapsed: 50);
      await complete('a', elapsed: 70, now: 3000);
      final row = (await dao.get('a'))!;
      expect(row.bestSeconds, 50);
      expect(row.elapsedSeconds, 70);
      expect(row.completedAt, 3000);
    });

    test('an equal time keeps the best time', () async {
      await complete('a', elapsed: 50);
      await complete('a', elapsed: 50);
      expect((await dao.get('a'))!.bestSeconds, 50);
    });
  });

  group('latestInProgress', () {
    test('is null with no rows', () async {
      expect(await dao.latestInProgress(), isNull);
    });

    test('picks the newest last_played_at', () async {
      await save('old', now: 100);
      await save('new', now: 300);
      await save('mid', now: 200);
      expect((await dao.latestInProgress())!.puzzleId, 'new');
    });

    test('ignores completed puzzles even if newer', () async {
      await save('a', now: 100);
      await complete('b', elapsed: 5, now: 500);
      expect((await dao.latestInProgress())!.puzzleId, 'a');
    });
  });

  group('total play time', () {
    test('starts at zero', () async {
      expect(await dao.totalPlaySeconds(), 0);
    });

    test('adds up across saves, completions and replays', () async {
      await save('a', played: 10);
      await save('a', played: 5);
      await complete('a', elapsed: 20, played: 5);
      await dao.addPlayTime(7);
      expect(await dao.totalPlaySeconds(), 27);
    });

    test('ignores zero and negative amounts', () async {
      await dao.addPlayTime(0);
      await dao.addPlayTime(-5);
      await save('a', played: 0);
      expect(await dao.totalPlaySeconds(), 0);
    });

    test(
      'is still added when the save is skipped for a completed row',
      () async {
        await complete('a', elapsed: 20, played: 20);
        await save('a', played: 4);
        expect(await dao.totalPlaySeconds(), 24);
      },
    );
  });

  group('ProgressProvider', () {
    late ProgressProvider provider;
    var now = 1000;

    setUp(() async {
      now = 1000;
      provider = ProgressProvider(
        dao,
        clock: () => DateTime.fromMillisecondsSinceEpoch(now),
      );
      await provider.load();
    });

    test('loads existing rows', () async {
      await save('a', now: 50);
      await complete('b', elapsed: 9);
      await provider.load();
      expect(provider.isInProgress('a'), isTrue);
      expect(provider.isCompleted('b'), isTrue);
      expect(provider.bestSeconds('b'), 9);
      expect(provider.resumePuzzleId, 'a');
    });

    test(
      'saveInProgress updates memory immediately and the database',
      () async {
        final saved = provider.saveInProgress(
          puzzleId: 'a',
          size: 5,
          gridJson: '["1"]',
          elapsedSeconds: 3,
        );
        expect(provider.isInProgress('a'), isTrue);
        expect(provider.resumePuzzleId, 'a');
        await saved;
        expect((await dao.get('a'))!.gridJson, '["1"]');
      },
    );

    test('resume picks the most recently played unfinished puzzle', () async {
      now = 100;
      await provider.saveInProgress(
        puzzleId: 'a',
        size: 5,
        gridJson: '[]',
        elapsedSeconds: 1,
      );
      now = 300;
      await provider.saveInProgress(
        puzzleId: 'b',
        size: 5,
        gridJson: '[]',
        elapsedSeconds: 1,
      );
      now = 200;
      await provider.saveInProgress(
        puzzleId: 'c',
        size: 5,
        gridJson: '[]',
        elapsedSeconds: 1,
      );
      expect(provider.resumePuzzleId, 'b');

      now = 400;
      await provider
          .completePuzzle(puzzleId: 'b', size: 5, elapsedSeconds: 9)
          .saved;
      expect(provider.resumePuzzleId, 'c');
    });

    test('completePuzzle reports first solve and new best', () async {
      final first = provider.completePuzzle(
        puzzleId: 'a',
        size: 5,
        elapsedSeconds: 50,
      );
      expect(first.isNewBest, isFalse);
      expect(first.bestSeconds, 50);
      await first.saved;

      final slower = provider.completePuzzle(
        puzzleId: 'a',
        size: 5,
        elapsedSeconds: 60,
      );
      expect(slower.isNewBest, isFalse);
      expect(slower.bestSeconds, 50);
      await slower.saved;

      final faster = provider.completePuzzle(
        puzzleId: 'a',
        size: 5,
        elapsedSeconds: 30,
      );
      expect(faster.isNewBest, isTrue);
      expect(faster.bestSeconds, 30);
      await faster.saved;

      expect((await dao.get('a'))!.bestSeconds, 30);
    });

    test('saving a completed puzzle leaves it completed', () async {
      await provider
          .completePuzzle(puzzleId: 'a', size: 5, elapsedSeconds: 50)
          .saved;
      await provider.saveInProgress(
        puzzleId: 'a',
        size: 5,
        gridJson: '[]',
        elapsedSeconds: 1,
      );
      expect(provider.isCompleted('a'), isTrue);
      expect(provider.resumePuzzleId, isNull);
    });
  });
}
