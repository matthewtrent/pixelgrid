import 'package:flutter_test/flutter_test.dart';
import 'package:pixelgrid/models/time_format.dart';
import 'package:pixelgrid/providers/stats_provider.dart';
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

  Future<void> complete(String id, int size, int seconds) =>
      dao.complete(puzzleId: id, size: size, elapsedSeconds: seconds, nowMs: 1);

  Future<void> inProgress(String id, int size) => dao.saveInProgress(
    puzzleId: id,
    size: size,
    gridJson: '[]',
    elapsedSeconds: 3,
    nowMs: 1,
  );

  group('formatDuration', () {
    test('dash for no value', () => expect(formatDuration(null), '–'));
    test('m:ss under an hour', () {
      expect(formatDuration(0), '0:00');
      expect(formatDuration(9), '0:09');
      expect(formatDuration(75), '1:15');
      expect(formatDuration(3599), '59:59');
    });
    test('h:mm:ss from an hour up', () {
      expect(formatDuration(3600), '1:00:00');
      expect(formatDuration(3661), '1:01:01');
    });
    test('negative is zero', () => expect(formatDuration(-1), '0:00'));
  });

  group('statsBySize', () {
    test('no rows gives no sizes', () async {
      expect(await dao.statsBySize(), isEmpty);
    });

    test('one completed puzzle', () async {
      await complete('a', 5, 42);
      final stats = await dao.statsBySize();
      expect(stats, hasLength(1));
      expect(stats.single.size, 5);
      expect(stats.single.completed, 1);
      expect(stats.single.fastestSeconds, 42);
      expect(stats.single.averageSeconds, 42);
    });

    test('several puzzles across sizes, smallest first', () async {
      await complete('c', 15, 600);
      await complete('a1', 5, 30);
      await complete('a2', 5, 50);
      await complete('a3', 5, 41);
      await complete('b1', 10, 200);

      final stats = await dao.statsBySize();
      expect(stats.map((s) => s.size), [5, 10, 15]);

      final five = stats[0];
      expect(five.completed, 3);
      expect(five.fastestSeconds, 30);
      expect(five.averageSeconds, 40); // (30 + 50 + 41) / 3 = 40.33

      expect(stats[1].completed, 1);
      expect(stats[1].fastestSeconds, 200);
      expect(stats[2].averageSeconds, 600);
    });

    test('average rounds to the nearest second', () async {
      await complete('a', 5, 10);
      await complete('b', 5, 11);
      expect((await dao.statsBySize()).single.averageSeconds, 11); // 10.5
    });

    test('in-progress puzzles are not counted', () async {
      await inProgress('x', 5);
      await inProgress('y', 10);
      await complete('a', 5, 20);
      final stats = await dao.statsBySize();
      expect(stats, hasLength(1));
      expect(stats.single.completed, 1);
    });

    test('replays count once and use the best time', () async {
      await complete('a', 5, 90);
      await complete('a', 5, 30);
      await complete('a', 5, 60);
      await complete('b', 5, 50);
      final five = (await dao.statsBySize()).single;
      expect(five.completed, 2);
      expect(five.fastestSeconds, 30);
      expect(five.averageSeconds, 40); // best times 30 and 50
    });
  });

  group('StatsProvider', () {
    test('every library size gets a section even with no data', () async {
      final provider = StatsProvider(dao);
      await provider.load();
      final sections = provider.sections({5: 3, 10: 1, 15: 1});

      expect(provider.isLoaded, isTrue);
      expect(sections.map((s) => s.stats.size), [5, 10, 15]);
      for (final section in sections) {
        expect(section.stats.completed, 0);
        expect(section.stats.fastestSeconds, isNull);
        expect(section.stats.averageSeconds, isNull);
      }
      expect(sections.first.available, 3);
      expect(provider.totalPlaySeconds, 0);
    });

    test('merges database stats with library sizes', () async {
      await complete('a', 5, 25);
      await complete('z', 20, 900); // size no longer in the library
      await dao.addPlayTime(125);

      final provider = StatsProvider(dao);
      await provider.load();
      final sections = provider.sections({5: 3, 10: 1});

      expect(sections.map((s) => s.stats.size), [5, 10, 20]);
      expect(sections[0].stats.completed, 1);
      expect(sections[0].stats.fastestSeconds, 25);
      expect(sections[1].stats.completed, 0);
      expect(sections[2].available, 0);
      expect(sections[2].stats.completed, 1);
      expect(provider.totalPlaySeconds, 125);
    });

    test('a library that loads later adds its sizes', () async {
      final provider = StatsProvider(dao);
      await provider.load();
      expect(provider.sections({}), isEmpty);
      expect(provider.sections({5: 3}).single.available, 3);
    });

    test('reports an error if the database fails', () async {
      final provider = StatsProvider(dao);
      await database.close();
      await provider.load();
      expect(provider.isLoaded, isFalse);
      expect(provider.error, isNotNull);
      // Reopen so tearDown can close it.
      database = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
    });
  });
}
