import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';
import 'package:pixelgrid/models/cell_state.dart';
import 'package:pixelgrid/providers/progress_provider.dart';
import 'package:pixelgrid/screens/how_to_play_screen.dart';
import 'package:pixelgrid/services/app_database.dart';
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

  Future<void> openDb(WidgetTester tester) async {
    database = (await tester.runAsync(
      () => AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      ),
    ))!;
    addTearDown(() => tester.runAsync(database.close));
  }

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      PixelGridApp(
        database: database,
        audioBackend: FakeAudioBackend(),
        httpClient: emptyRemote(),
      ),
    );
    await settle(tester);
  }

  Future<void> complete(WidgetTester tester, String id, int size) =>
      tester.runAsync(
        () => database.progress.complete(
          puzzleId: id,
          size: size,
          elapsedSeconds: 30,
          nowMs: 1,
          playedSeconds: 30,
        ),
      );

  String text(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;

  String quickStartLabel(WidgetTester tester) {
    final button = find.byKey(const Key('quick-start'));
    return tester
        .widget<Text>(find.descendant(of: button, matching: find.byType(Text)))
        .data!;
  }

  group('How to Play', () {
    testWidgets('explains rules, clues and controls', (tester) async {
      await openDb(tester);
      await start(tester);
      await tester.tap(find.text('How to Play'));
      await settle(tester);

      expect(find.text('Reading the clues'), findsOneWidget);
      expect(find.byKey(const Key('how-to-play-example')), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await frames(tester);
      expect(find.text('Controls'), findsOneWidget);
      for (final control in ['Tap', 'Long-press', 'Drag']) {
        expect(find.text(control), findsOneWidget, reason: control);
      }

      // Scroll by content, not by a fixed distance, so editing the copy
      // above does not move this out of view.
      await tester.scrollUntilVisible(
        find.text('Tips'),
        300,
        scrollable: find.byType(Scrollable),
      );
      await frames(tester);
      expect(find.text('Tips'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('5x5 is Easy'),
        300,
        scrollable: find.byType(Scrollable),
      );
      await frames(tester);
      expect(find.textContaining('5x5 is Easy'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await settle(tester);
      expect(find.text('PixelGrid'), findsOneWidget);
    });

    testWidgets('the example is solved, marked, and cannot be changed', (
      tester,
    ) async {
      await openDb(tester);
      await start(tester);
      await tester.tap(find.text('How to Play'));
      await settle(tester);

      final board = find.byKey(const Key('how-to-play-example'));
      final game = tester.widget<GameBoard>(board).game;
      final solution = HowToPlayScreen.example.solution;
      for (var r = 0; r < 5; r++) {
        for (var c = 0; c < 5; c++) {
          expect(
            game.cell(r, c),
            solution[r][c] ? CellState.filled : CellState.marked,
            reason: '$r,$c',
          );
        }
      }

      final inner = find.descendant(
        of: board,
        matching: find.byKey(GameBoard.boardKey),
      );
      final geometry = BoardGeometry.fit(
        HowToPlayScreen.example,
        tester.getSize(inner),
      );
      await tester.tapAt(tester.getTopLeft(inner) + geometry.cellCenter(1, 1));
      await frames(tester);
      expect(game.cell(1, 1), CellState.filled);
    });
  });

  group('Home summary', () {
    testWidgets(
      'a fresh install shows zero and quick-starts the first puzzle',
      (tester) async {
        await openDb(tester);
        await start(tester);

        expect(text(tester, 'home-solved'), 'Solved 0 of 5');
        expect(text(tester, 'home-solved-5'), '0 / 3');
        expect(text(tester, 'home-solved-10'), '0 / 1');
        expect(text(tester, 'home-solved-15'), '0 / 1');
        expect(text(tester, 'home-time'), '0:00');
        expect(find.text('Easy (5x5)'), findsOneWidget);
        expect(find.text('Medium (10x10)'), findsOneWidget);
        expect(find.text('Hard (15x15)'), findsOneWidget);
        expect(quickStartLabel(tester), 'Quick start: Mug (5x5)');
      },
    );

    testWidgets('quick start skips solved puzzles and opens the next one', (
      tester,
    ) async {
      await openDb(tester);
      await complete(tester, '5x5-001', 5);
      await complete(tester, '5x5-002', 5);
      await start(tester);

      expect(text(tester, 'home-solved'), 'Solved 2 of 5');
      expect(text(tester, 'home-solved-5'), '2 / 3');
      expect(text(tester, 'home-time'), '1:00');
      expect(quickStartLabel(tester), 'Quick start: Sun (5x5)');

      await tester.tap(find.byKey(const Key('quick-start')));
      await settle(tester);
      expect(find.text('Sun'), findsOneWidget);
      expect(find.byKey(GameBoard.boardKey), findsOneWidget);

      await tester.tap(find.byIcon(Icons.home));
      await settle(tester);
    });

    testWidgets('once everything is solved, quick start is disabled', (
      tester,
    ) async {
      await openDb(tester);
      for (final (id, size) in [
        ('5x5-001', 5),
        ('5x5-002', 5),
        ('5x5-003', 5),
        ('10x10-001', 10),
        ('15x15-001', 15),
      ]) {
        await complete(tester, id, size);
      }
      await start(tester);

      expect(text(tester, 'home-solved'), 'Solved 5 of 5');
      expect(quickStartLabel(tester), 'All puzzles solved!');
      final button = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('quick-start')),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('time played goes up after playing and returning Home', (
      tester,
    ) async {
      await openDb(tester);
      await start(tester);

      await tester.tap(find.byKey(const Key('quick-start')));
      await settle(tester);
      final board = find.byKey(GameBoard.boardKey);
      final game = tester.widget<GameBoard>(find.byType(GameBoard)).game;
      final geometry = BoardGeometry.fit(game.puzzle, tester.getSize(board));
      await tester.tapAt(tester.getTopLeft(board) + geometry.cellCenter(0, 0));
      await tester.pump(const Duration(seconds: 65));
      await tester.tap(find.byIcon(Icons.home));
      await settle(tester);

      // About 65 seconds; the clock may tick once more while leaving.
      expect(text(tester, 'home-time'), anyOf('1:05', '1:06', '1:07'));
      expect(text(tester, 'home-solved'), 'Solved 0 of 5');
      // The unfinished puzzle is now offered by the one start button, which
      // says it will carry on rather than start over. Resume is gone.
      expect(find.text('Resume'), findsNothing);
      expect(quickStartLabel(tester), 'Continue: Mug (5x5)');
      final startButton = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('quick-start')),
      );
      expect(startButton.onPressed, isNotNull);
    });

    testWidgets('the start button reopens the unfinished puzzle', (
      tester,
    ) async {
      await openDb(tester);
      await start(tester);

      // Leave the second puzzle unfinished, so continuing it differs from
      // starting the first one.
      await tester.tap(find.text('Puzzles'));
      await settle(tester);
      await tester.tap(find.text('Sun'));
      await settle(tester);
      final board = find.byKey(GameBoard.boardKey);
      final game = tester.widget<GameBoard>(find.byType(GameBoard)).game;
      final geometry = BoardGeometry.fit(game.puzzle, tester.getSize(board));
      await tester.tapAt(tester.getTopLeft(board) + geometry.cellCenter(0, 0));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byIcon(Icons.home));
      await settle(tester);

      expect(quickStartLabel(tester), 'Continue: Sun (5x5)');
      await tester.tap(find.byKey(const Key('quick-start')));
      await settle(tester);
      expect(find.text('Sun'), findsOneWidget);
      expect(find.byKey(GameBoard.boardKey), findsOneWidget);

      await tester.tap(find.byIcon(Icons.home));
      await settle(tester);
    });
  });

  test(
    'ProgressProvider keeps total play time in step with the database',
    () async {
      final db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      addTearDown(db.close);
      await db.progress.addPlayTime(100);

      final provider = ProgressProvider(db.progress);
      await provider.load();
      expect(provider.totalPlaySeconds, 100);

      await provider.saveInProgress(
        puzzleId: 'a',
        size: 5,
        gridJson: '[]',
        elapsedSeconds: 10,
        playedSeconds: 10,
      );
      await provider
          .completePuzzle(
            puzzleId: 'a',
            size: 5,
            elapsedSeconds: 15,
            playedSeconds: 5,
          )
          .saved;
      await provider.addPlayTime(7);
      await provider.addPlayTime(-3); // ignored

      expect(provider.totalPlaySeconds, 122);
      expect(await db.progress.totalPlaySeconds(), 122);
    },
  );

  testWidgets('smoke test: the main flow from the wireframe', (tester) async {
    await openDb(tester);
    await start(tester);

    // Home -> Puzzles -> a puzzle.
    await tester.tap(find.text('Puzzles'));
    await settle(tester);
    expect(find.text('Puzzle Select'), findsOneWidget);
    await tester.tap(find.text('Small Boat'));
    await settle(tester);
    expect(find.byKey(GameBoard.boardKey), findsOneWidget);

    // Android back -> Puzzle Select -> bottom bar Home.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Puzzle Select'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
    expect(find.byKey(const Key('home-summary')), findsOneWidget);

    // Every other page opens and closes back to Home.
    for (final page in ['Stats', 'Settings', 'How to Play']) {
      await tester.tap(find.text(page));
      await settle(tester);
      expect(find.byIcon(Icons.close), findsOneWidget, reason: page);
      await tester.tap(find.byIcon(Icons.close));
      await settle(tester);
      expect(find.byKey(const Key('home-summary')), findsOneWidget);
    }
  });
}
