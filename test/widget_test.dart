import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';

import 'helpers/fake_audio_backend.dart';
import 'helpers/fake_http.dart';

import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/widgets/game_board.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Lets database writes started by the app finish. sqflite_common_ffi does
/// real work on another isolate, and its replies are handled in the fake-time
/// zone, so real waits and pumps have to alternate.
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

  Future<void> launch(WidgetTester tester) async {
    database = (await tester.runAsync(
      () => AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      ),
    ))!;
    addTearDown(() => tester.runAsync(database.close));
    await tester.pumpWidget(
      PixelGridApp(
        httpClient: emptyRemote(),
        audioBackend: FakeAudioBackend(),
        database: database,
      ),
    );
    await settle(tester);
  }

  testWidgets('launches on Home offering the first puzzle', (tester) async {
    await launch(tester);

    expect(find.text('PixelGrid'), findsOneWidget);
    expect(find.text('Puzzles'), findsOneWidget);
    // Nothing has been played, so the single start button offers a fresh
    // start rather than carrying anything on. There is no Resume button.
    expect(find.text('Resume'), findsNothing);
    final start = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('quick-start')),
    );
    expect(start.onPressed, isNotNull);
    expect(find.textContaining('Quick start:'), findsOneWidget);

    await drain(tester);
  });

  for (final entry in {
    'Stats': 'Total play time:',
    'Settings': 'Highlight mistakes',
    'How to Play': 'Reading the clues',
  }.entries) {
    testWidgets('${entry.key} opens and X returns to Home', (tester) async {
      await launch(tester);

      await tester.tap(find.text(entry.key));
      await settle(tester);
      expect(find.text(entry.value), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await settle(tester);
      expect(find.text('PixelGrid'), findsOneWidget);
    });
  }

  testWidgets('Puzzles opens Puzzle Select and a puzzle; Home returns', (
    tester,
  ) async {
    await launch(tester);

    await tester.tap(find.text('Puzzles'));
    await settle(tester);
    expect(find.text('Puzzle Select'), findsOneWidget);
    expect(find.text('5x5'), findsOneWidget);
    expect(find.text('10x10'), findsOneWidget);
    expect(find.text('15x15'), findsOneWidget);
    expect(find.text('Mug'), findsOneWidget);
    expect(find.text('Medium Boat'), findsOneWidget);

    await tester.tap(find.text('Mug'));
    await settle(tester);
    expect(find.text('Mug'), findsWidgets);
    expect(find.byKey(GameBoard.boardKey), findsOneWidget);

    // Bottom bar: Settings opens, X returns to the puzzle.
    await tester.tap(find.text('Settings'));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);
    expect(find.byKey(GameBoard.boardKey), findsOneWidget);

    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
    expect(find.text('PixelGrid'), findsOneWidget);

    await drain(tester);
  });
}
