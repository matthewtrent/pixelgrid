import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/services/settings_dao.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  Future<AppDatabase> openMemory() =>
      AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);

  group('schema', () {
    test('creates the three tables', () async {
      final database = await openMemory();
      final rows = await database.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%' ORDER BY name",
      );
      expect(rows.map((r) => r['name']), [
        'puzzle_cache',
        'puzzle_progress',
        'settings',
      ]);
      await database.close();
    });

    test('puzzle_progress has the planned columns', () async {
      final database = await openMemory();
      final rows = await database.db.rawQuery(
        'PRAGMA table_info(puzzle_progress)',
      );
      expect(rows.map((r) => r['name']), [
        'puzzle_id',
        'size',
        'state',
        'grid_json',
        'elapsed_seconds',
        'best_seconds',
        'completed_at',
        'last_played_at',
      ]);
      await database.close();
    });

    test('puzzle_progress rejects an unknown state', () async {
      final database = await openMemory();
      await expectLater(
        database.db.insert('puzzle_progress', {
          'puzzle_id': 'x',
          'size': 5,
          'state': 'bogus',
        }),
        throwsA(isA<DatabaseException>()),
      );
      await database.close();
    });

    test('database version is 1', () async {
      final database = await openMemory();
      expect(await database.db.getVersion(), AppDatabase.version);
      await database.close();
    });
  });

  group('SettingsDao', () {
    late AppDatabase database;
    late SettingsDao dao;

    setUp(() async {
      database = await openMemory();
      dao = database.settings;
    });

    tearDown(() => database.close());

    test('returns the default when there is no row', () async {
      expect(await dao.get(SettingsDao.themeMode), 'system');
      expect(await dao.get(SettingsDao.musicVolume), '70');
      expect(await dao.getBool(SettingsDao.musicEnabled), isTrue);
    });

    test('show_mistakes defaults to on', () async {
      expect(await dao.getBool(SettingsDao.showMistakes), isTrue);
      await dao.setBool(SettingsDao.showMistakes, false);
      expect(await dao.getBool(SettingsDao.showMistakes), isFalse);
    });

    test('getAll returns every default with stored values on top', () async {
      await dao.set(SettingsDao.accentColor, 'teal');
      await dao.set('unrelated_key', 'x');
      final all = await dao.getAll();
      expect(all.keys.toSet(), SettingsDao.defaults.keys.toSet());
      expect(all[SettingsDao.accentColor], 'teal');
      expect(all[SettingsDao.themeMode], 'system');
    });

    test('returns null for an unknown key with no row', () async {
      expect(await dao.get('no_such_key'), isNull);
    });

    test('set then get returns the stored value', () async {
      await dao.setBool(SettingsDao.musicEnabled, false);
      expect(await dao.getBool(SettingsDao.musicEnabled), isFalse);
    });

    test('set overwrites an existing value', () async {
      await dao.set('k', 'one');
      await dao.set('k', 'two');
      expect(await dao.get('k'), 'two');
      final count = await database.db.rawQuery(
        "SELECT COUNT(*) AS n FROM settings WHERE key = 'k'",
      );
      expect(count.single['n'], 1);
    });
  });

  test('a stored value survives close and reopen', () async {
    final dir = await Directory.systemTemp.createTemp('pixelgrid_db_test');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/test.db';

    final first = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    await first.settings.set(SettingsDao.themeMode, 'dark');
    await first.close();

    final second = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    expect(await second.settings.get(SettingsDao.themeMode), 'dark');
    await second.close();
  });
}
