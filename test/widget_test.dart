import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';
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

/// sqflite_common_ffi runs on real isolates, so database work has to happen
/// outside the fake-async zone that testWidgets uses.
Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() async {
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pump();
  });
  await frames(tester);
}

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase database;

  Future<void> launch(WidgetTester tester) async {
    database = (await tester.runAsync(
      () => AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      ),
    ))!;
    addTearDown(() => tester.runAsync(database.close));
    await tester.pumpWidget(PixelGridApp(database: database));
  }

  testWidgets('launches on Home with Resume disabled', (tester) async {
    await launch(tester);

    expect(find.text('PixelGrid'), findsOneWidget);
    expect(find.text('Play'), findsOneWidget);
    final resume = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Resume'),
    );
    expect(resume.onPressed, isNull);

    await drain(tester);
  });

  for (final entry in {
    'Stats': 'Stats coming soon',
    'Settings': 'Placeholder toggle (temporary)',
    'How to Play': 'How to play coming soon',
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

  testWidgets('Play opens Puzzle Select and a puzzle; Home returns', (
    tester,
  ) async {
    await launch(tester);

    await tester.tap(find.text('Play'));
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

  testWidgets('Settings toggle is saved to the database', (tester) async {
    await launch(tester);

    await tester.tap(find.text('Settings'));
    await settle(tester);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );

    await tester.tap(find.byType(SwitchListTile));
    await settle(tester);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );

    final stored = await tester.runAsync(
      () => database.settings.getBool('placeholder_toggle'),
    );
    expect(stored, isTrue);

    // Reopening the screen reads the saved value back.
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );

    await drain(tester);
  });
}
