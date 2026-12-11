import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';
import 'package:pixelgrid/providers/settings_provider.dart';
import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/services/settings_dao.dart';
import 'package:pixelgrid/widgets/game_board.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fake_audio_backend.dart';
import '../helpers/fake_http.dart';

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
  late FakeAudioBackend backend;

  Future<void> launch(WidgetTester tester) async {
    database = (await tester.runAsync(
      () => AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      ),
    ))!;
    addTearDown(() => tester.runAsync(database.close));
    backend = FakeAudioBackend();
    await tester.pumpWidget(
      PixelGridApp(
        httpClient: emptyRemote(),
        database: database,
        audioBackend: backend,
      ),
    );
    await settle(tester);
  }

  Future<void> openSun(WidgetTester tester) async {
    await tester.tap(find.text('Puzzles'));
    await settle(tester);
    await tester.tap(find.text('Sun'));
    await settle(tester);
  }

  testWidgets('music starts on Home and keeps playing on every screen', (
    tester,
  ) async {
    await launch(tester);
    expect(backend.musicCalls, ['start music.mp3 0.7']);

    await openSun(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
    await tester.tap(find.text('Stats'));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);

    // Started once, never stopped or restarted by navigation.
    expect(backend.musicCalls, ['start music.mp3 0.7']);
  });

  testWidgets('with music off it never starts, and ticking it starts it', (
    tester,
  ) async {
    database = (await tester.runAsync(
      () => AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      ),
    ))!;
    addTearDown(() => tester.runAsync(database.close));
    final settings = SettingsProvider(database.settings);
    await tester.runAsync(() async {
      await database.settings.setBool(SettingsDao.musicEnabled, false);
      await settings.load();
    });
    backend = FakeAudioBackend();
    await tester.pumpWidget(
      PixelGridApp(
        httpClient: emptyRemote(),
        database: database,
        settings: settings,
        audioBackend: backend,
      ),
    );
    await settle(tester);
    expect(backend.musicCalls, isEmpty);

    await tester.tap(find.text('Settings'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('setting-music')));
    await settle(tester);
    expect(backend.musicCalls, ['start music.mp3 0.7']);
  });

  testWidgets('the volume slider changes the music while it plays', (
    tester,
  ) async {
    await launch(tester);
    await openSun(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);

    final slider = find.byKey(const Key('setting-music-volume'));
    final rect = tester.getRect(slider);
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await gesture.moveTo(Offset(rect.left - 50, rect.center.dy));
    await gesture.up();
    await settle(tester);
    expect(backend.musicCalls.last, 'volume 0.0');

    // Unticking Music stops it.
    await tester.tap(find.byKey(const Key('setting-music')));
    await settle(tester);
    expect(backend.musicCalls.last, 'stop');

    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
  });

  testWidgets('tapping a cell plays the fill sound, solving plays win', (
    tester,
  ) async {
    await launch(tester);
    await openSun(tester);
    final game = tester.widget<GameBoard>(find.byType(GameBoard)).game;
    final board = find.byKey(GameBoard.boardKey);
    final geometry = BoardGeometry.fit(game.puzzle, tester.getSize(board));

    var first = true;
    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 5; c++) {
        if (!game.puzzle.solution[r][c]) continue;
        await tester.tapAt(
          tester.getTopLeft(board) + geometry.cellCenter(r, c),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        if (first) {
          expect(backend.effects, ['effect fill.ogg']);
          first = false;
        }
      }
    }
    await frames(tester);
    expect(backend.effects.last, 'effect win.ogg');
    expect(backend.effects.where((e) => e == 'effect win.ogg'), hasLength(1));

    await tester.tap(find.text('Close'));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
  });

  testWidgets('sound effects checkbox silences effects', (tester) async {
    await launch(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('setting-sound-effects')));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);

    await openSun(tester);
    final game = tester.widget<GameBoard>(find.byType(GameBoard)).game;
    final board = find.byKey(GameBoard.boardKey);
    final geometry = BoardGeometry.fit(game.puzzle, tester.getSize(board));
    await tester.tapAt(tester.getTopLeft(board) + geometry.cellCenter(0, 0));
    await settle(tester);
    expect(backend.effects, isEmpty);
    expect(backend.musicCalls, ['start music.mp3 0.7']);

    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
  });
}
