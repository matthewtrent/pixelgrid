import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/providers/settings_provider.dart';
import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/services/settings_dao.dart';
import 'package:pixelgrid/theme/app_theme.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase database;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() => database.close());

  Future<SettingsProvider> loaded() async {
    final provider = SettingsProvider(database.settings);
    await provider.load();
    return provider;
  }

  test('defaults before and after loading an empty database', () async {
    final provider = SettingsProvider(database.settings);
    void checkDefaults() {
      expect(provider.themeMode, ThemeMode.system);
      expect(provider.accent, AccentColor.purple);
      expect(provider.musicVolume, 70);
      expect(provider.musicEnabled, isTrue);
      expect(provider.soundEffectsEnabled, isTrue);
      expect(provider.showMistakes, isTrue);
    }

    checkDefaults();
    expect(provider.isLoaded, isFalse);
    await provider.load();
    expect(provider.isLoaded, isTrue);
    checkDefaults();
  });

  test('every setter updates memory and the database', () async {
    final provider = await loaded();
    var notified = 0;
    provider.addListener(() => notified++);

    await provider.setThemeMode(ThemeMode.dark);
    await provider.setAccent(AccentColor.teal);
    await provider.setMusicVolume(35);
    await provider.setMusicEnabled(false);
    await provider.setSoundEffectsEnabled(false);
    await provider.setShowMistakes(false);

    expect(notified, 6);
    expect(provider.themeMode, ThemeMode.dark);
    expect(provider.accent, AccentColor.teal);
    expect(provider.musicVolume, 35);
    expect(provider.musicEnabled, isFalse);
    expect(provider.soundEffectsEnabled, isFalse);
    expect(provider.showMistakes, isFalse);

    final stored = await database.settings.getAll();
    expect(stored, {
      SettingsDao.themeMode: 'dark',
      SettingsDao.accentColor: 'teal',
      SettingsDao.musicVolume: '35',
      SettingsDao.musicEnabled: 'false',
      SettingsDao.soundEffectsEnabled: 'false',
      SettingsDao.showMistakes: 'false',
    });
  });

  test('setting the same value does not notify', () async {
    final provider = await loaded();
    var notified = 0;
    provider.addListener(() => notified++);
    await provider.setThemeMode(ThemeMode.system);
    await provider.setAccent(AccentColor.purple);
    await provider.setMusicEnabled(true);
    expect(notified, 0);
  });

  test('settings survive closing and reopening the database', () async {
    final dir = await Directory.systemTemp.createTemp('pixelgrid_settings');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/settings.db';

    final first = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    final a = SettingsProvider(first.settings);
    await a.load();
    await a.setThemeMode(ThemeMode.light);
    await a.setAccent(AccentColor.orange);
    await a.setMusicVolume(5);
    await a.setShowMistakes(false);
    await first.close();

    final second = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    final b = SettingsProvider(second.settings);
    await b.load();
    expect(b.themeMode, ThemeMode.light);
    expect(b.accent, AccentColor.orange);
    expect(b.musicVolume, 5);
    expect(b.showMistakes, isFalse);
    expect(b.musicEnabled, isTrue); // never changed
    await second.close();
  });

  test('corrupt stored values fall back to defaults', () async {
    final dao = database.settings;
    await dao.set(SettingsDao.themeMode, 'sepia');
    await dao.set(SettingsDao.accentColor, 'chartreuse');
    await dao.set(SettingsDao.musicVolume, 'loud');
    await dao.set(SettingsDao.musicEnabled, 'yes');
    final provider = await loaded();
    expect(provider.themeMode, ThemeMode.system);
    expect(provider.accent, AccentColor.purple);
    expect(provider.musicVolume, 70);
    expect(provider.musicEnabled, isTrue);
  });

  test('volume is clamped to 0..100 when stored and when set', () async {
    await database.settings.set(SettingsDao.musicVolume, '250');
    final provider = await loaded();
    expect(provider.musicVolume, 100);

    await provider.setMusicVolume(-10);
    expect(provider.musicVolume, 0);
    expect(await database.settings.get(SettingsDao.musicVolume), '0');
  });

  test('previewMusicVolume changes memory but does not save', () async {
    final provider = await loaded();
    provider.previewMusicVolume(20);
    expect(provider.musicVolume, 20);
    expect(await database.settings.get(SettingsDao.musicVolume), '70');

    await provider.setMusicVolume(20);
    expect(await database.settings.get(SettingsDao.musicVolume), '20');
  });

  test('every accent id round trips', () {
    for (final accent in AccentColor.values) {
      expect(AccentColor.fromId(accent.id), accent);
    }
    expect(AccentColor.values.length, inInclusiveRange(5, 6));
  });
}
