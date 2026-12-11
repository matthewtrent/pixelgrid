import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';

import '../helpers/fake_audio_backend.dart';
import '../helpers/fake_http.dart';

import 'package:pixelgrid/models/puzzle.dart';
import 'package:pixelgrid/providers/settings_provider.dart';
import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/services/settings_dao.dart';
import 'package:pixelgrid/theme/app_theme.dart';
import 'package:pixelgrid/widgets/game_board.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Lets database work started by the app finish (see widget_test.dart).
Future<void> drain(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

/// Pumps a few frames. pumpAndSettle cannot be used once a puzzle is open,
/// because the game clock keeps scheduling frames.
Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> settle(WidgetTester tester) async {
  await drain(tester);
  await frames(tester);
}

void main() {
  setUpAll(sqfliteFfiInit);
  setUp(rootBundle.clear);

  late AppDatabase database;

  Future<void> openDb(WidgetTester tester) async {
    database = (await tester.runAsync(
      () => AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      ),
    ))!;
    addTearDown(() => tester.runAsync(database.close));
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.pumpWidget(
      PixelGridApp(
        httpClient: emptyRemote(),
        audioBackend: FakeAudioBackend(),
        database: database,
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);
  }

  MaterialApp app(WidgetTester tester) =>
      tester.widget<MaterialApp>(find.byType(MaterialApp));

  Future<void> pick(WidgetTester tester, String key, String label) async {
    await tester.tap(find.byKey(Key(key)));
    await settle(tester);
    // The open menu shows a second copy of each item; tap the last one.
    await tester.tap(find.text(label).last);
    await settle(tester);
  }

  Future<String?> stored(WidgetTester tester, String key) =>
      tester.runAsync<String?>(() => database.settings.get(key));

  testWidgets('shows every control with default values', (tester) async {
    await openDb(tester);
    await openSettings(tester);

    expect(find.byKey(const Key('setting-theme-mode')), findsOneWidget);
    expect(find.byKey(const Key('setting-accent')), findsOneWidget);
    expect(find.byKey(const Key('setting-music-volume')), findsOneWidget);
    expect(find.text('70%'), findsOneWidget);
    for (final key in [
      'setting-music',
      'setting-sound-effects',
      'setting-show-mistakes',
    ]) {
      expect(
        tester.widget<CheckboxListTile>(find.byKey(Key(key))).value,
        isTrue,
      );
    }
    expect(app(tester).themeMode, ThemeMode.system);
  });

  testWidgets('changing the theme changes MaterialApp.themeMode', (
    tester,
  ) async {
    await openDb(tester);
    await openSettings(tester);

    await pick(tester, 'setting-theme-mode', 'Dark');
    expect(app(tester).themeMode, ThemeMode.dark);
    expect(await stored(tester, SettingsDao.themeMode), 'dark');

    await pick(tester, 'setting-theme-mode', 'Light');
    expect(app(tester).themeMode, ThemeMode.light);
    expect(await stored(tester, SettingsDao.themeMode), 'light');
  });

  testWidgets('changing the accent changes the color scheme', (tester) async {
    await openDb(tester);
    await openSettings(tester);
    final before = app(tester).theme!.colorScheme.primary;

    await pick(tester, 'setting-accent', 'Teal');

    final expected = AppTheme.light(AccentColor.teal).colorScheme.primary;
    expect(app(tester).theme!.colorScheme.primary, expected);
    expect(app(tester).theme!.colorScheme.primary, isNot(before));
    expect(
      app(tester).darkTheme!.colorScheme.primary,
      AppTheme.dark(AccentColor.teal).colorScheme.primary,
    );
    expect(await stored(tester, SettingsDao.accentColor), 'teal');
  });

  testWidgets('checkboxes toggle and save', (tester) async {
    await openDb(tester);
    await openSettings(tester);

    for (final (key, dbKey) in [
      ('setting-music', SettingsDao.musicEnabled),
      ('setting-sound-effects', SettingsDao.soundEffectsEnabled),
      ('setting-show-mistakes', SettingsDao.showMistakes),
    ]) {
      await tester.tap(find.byKey(Key(key)));
      await settle(tester);
      expect(
        tester.widget<CheckboxListTile>(find.byKey(Key(key))).value,
        isFalse,
        reason: key,
      );
      expect(await stored(tester, dbKey), 'false', reason: key);
    }
  });

  testWidgets('the volume slider updates the label and saves on release', (
    tester,
  ) async {
    await openDb(tester);
    await openSettings(tester);

    final slider = find.byKey(const Key('setting-music-volume'));
    final rect = tester.getRect(slider);
    // Drag the thumb to the far left.
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await gesture.moveTo(Offset(rect.left - 50, rect.center.dy));
    await tester.pump();
    expect(find.text('0%'), findsWidgets);
    await gesture.up();
    await settle(tester);

    expect(await stored(tester, SettingsDao.musicVolume), '0');
  });

  testWidgets('the volume slider is disabled while music is off', (
    tester,
  ) async {
    await openDb(tester);
    await openSettings(tester);

    await tester.tap(find.byKey(const Key('setting-music')));
    await settle(tester);
    final slider = tester.widget<Slider>(
      find.byKey(const Key('setting-music-volume')),
    );
    expect(slider.onChanged, isNull);
  });

  testWidgets('saved settings apply on the first frame when preloaded', (
    tester,
  ) async {
    await openDb(tester);
    final settings = SettingsProvider(database.settings);
    await tester.runAsync(() async {
      await database.settings.set(SettingsDao.themeMode, 'dark');
      await database.settings.set(SettingsDao.accentColor, 'pink');
      await settings.load();
    });

    await tester.pumpWidget(
      PixelGridApp(
        httpClient: emptyRemote(),
        audioBackend: FakeAudioBackend(),
        database: database,
        settings: settings,
      ),
    );
    // No waiting: the very first frame already has the saved theme.
    expect(app(tester).themeMode, ThemeMode.dark);
    expect(
      app(tester).darkTheme!.colorScheme.primary,
      AppTheme.dark(AccentColor.pink).colorScheme.primary,
    );
    await drain(tester);
  });

  testWidgets('settings survive an app restart', (tester) async {
    await openDb(tester);
    await openSettings(tester);
    await pick(tester, 'setting-theme-mode', 'Dark');
    await tester.tap(find.byKey(const Key('setting-show-mistakes')));
    await settle(tester);

    await tester.pumpWidget(const SizedBox());
    await drain(tester);
    await tester.pumpWidget(
      PixelGridApp(
        httpClient: emptyRemote(),
        audioBackend: FakeAudioBackend(),
        database: database,
      ),
    );
    await settle(tester);

    expect(app(tester).themeMode, ThemeMode.dark);
    await tester.tap(find.text('Settings'));
    await settle(tester);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const Key('setting-show-mistakes')),
          )
          .value,
      isFalse,
    );
  });

  testWidgets('turning off mistakes mid-puzzle applies straight away', (
    tester,
  ) async {
    await openDb(tester);
    await tester.pumpWidget(
      PixelGridApp(
        httpClient: emptyRemote(),
        audioBackend: FakeAudioBackend(),
        database: database,
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Puzzles'));
    await settle(tester);
    await tester.tap(find.text('Sun'));
    await settle(tester);

    // Fill (0,1), which the Sun solution leaves blank.
    final sun = tester.widget<GameBoard>(find.byType(GameBoard)).game;
    final Puzzle puzzle = sun.puzzle;
    final board = find.byKey(GameBoard.boardKey);
    final geometry = BoardGeometry.fit(puzzle, tester.getSize(board));
    await tester.tapAt(tester.getTopLeft(board) + geometry.cellCenter(0, 1));
    await tester.pump();
    expect(sun.isMistake(0, 1), isTrue);

    // Bottom bar > Settings > untick > X.
    await tester.tap(find.text('Settings'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('setting-show-mistakes')));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);

    expect(sun.showMistakes, isFalse);
    expect(sun.isMistake(0, 1), isFalse);

    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
  });
}
