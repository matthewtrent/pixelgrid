import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';

import '../helpers/fake_audio_backend.dart';
import '../helpers/fake_http.dart';

import 'package:pixelgrid/models/cell_state.dart';
import 'package:pixelgrid/models/puzzle.dart';
import 'package:pixelgrid/models/puzzle_progress.dart';
import 'package:pixelgrid/models/time_format.dart';
import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/widgets/game_board.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Lets database writes started by the app finish (see widget_test.dart).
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

final sun = Puzzle(
  id: '5x5-003',
  name: 'Sun',
  creator: 'Matthew',
  solution: [
    for (final row in ['10101', '01110', '11011', '01110', '10101'])
      [for (final ch in row.split('')) ch == '1'],
  ],
);

void main() {
  setUpAll(sqfliteFfiInit);

  // rootBundle caches asset loads. A cached load from an earlier test belongs
  // to that test's fake-time zone and never finishes in this one.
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

  Future<void> openSunFromHome(WidgetTester tester) async {
    await tester.tap(find.text('Puzzles'));
    await settle(tester);
    await tester.tap(find.text('Sun'));
    await settle(tester);
  }

  Offset cell(WidgetTester tester, int r, int c) {
    final board = find.byKey(GameBoard.boardKey);
    final geometry = BoardGeometry.fit(sun, tester.getSize(board));
    return tester.getTopLeft(board) + geometry.cellCenter(r, c);
  }

  String timer(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('puzzle-timer'))).data!;

  /// Home's one start button, which continues an unfinished puzzle when
  /// there is one and otherwise starts the next unsolved puzzle.
  final startButton = find.byKey(const Key('quick-start'));

  String startLabel(WidgetTester tester) => tester
      .widget<Text>(
        find.descendant(of: startButton, matching: find.byType(Text)),
      )
      .data!;

  testWidgets('the timer counts up while playing', (tester) async {
    await launch(tester);
    await openSunFromHome(tester);

    expect(timer(tester), '0:00:00');
    await tester.pump(const Duration(seconds: 3));
    expect(timer(tester), '0:00:03');

    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
  });

  testWidgets('half-solve, leave, Continue restores grid and time', (
    tester,
  ) async {
    await launch(tester);
    // Nothing to carry on with yet.
    expect(startLabel(tester), startsWith('Quick start:'));

    await openSunFromHome(tester);
    await tester.tapAt(cell(tester, 0, 0));
    await tester.tapAt(cell(tester, 1, 1));
    await tester.longPressAt(cell(tester, 0, 1));
    await tester.pump(const Duration(seconds: 5));
    await drain(tester);
    expect(timer(tester), isNot('0:00:00'));

    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);

    // The save reached the database.
    final row = (await tester.runAsync(
      () => database.progress.get('5x5-003'),
    ))!;
    expect(row.state, ProgressState.inProgress);
    expect(row.gridJson, '["12000","01000","00000","00000","00000"]');

    // The start button now offers to carry on with Sun, and reopens it with
    // the same state.
    expect(startLabel(tester), 'Continue: Sun (5x5)');
    await tester.tap(startButton);
    await settle(tester);

    expect(find.text('Sun'), findsOneWidget);
    final game = tester.widget<GameBoard>(find.byType(GameBoard)).game;
    expect(game.cell(0, 0), CellState.filled);
    expect(game.cell(1, 1), CellState.filled);
    expect(game.cell(0, 1), CellState.marked);
    expect(game.cell(2, 2), CellState.empty);
    expect(game.elapsedSeconds, row.elapsedSeconds);
    // The clock runs for a frame or two while leaving, so compare with what
    // was saved rather than what was last on screen.
    expect(timer(tester), formatClock(row.elapsedSeconds));
    expect(row.elapsedSeconds, greaterThanOrEqualTo(5));

    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
  });

  testWidgets('progress survives an app restart', (tester) async {
    await launch(tester);
    await openSunFromHome(tester);
    await tester.tapAt(cell(tester, 2, 0));
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);

    // A fresh widget tree reads everything back from the same database.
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

    expect(startLabel(tester), 'Continue: Sun (5x5)');
    await tester.tap(startButton);
    await settle(tester);
    final game = tester.widget<GameBoard>(find.byType(GameBoard)).game;
    expect(game.cell(2, 0), CellState.filled);
    expect(game.elapsedSeconds, greaterThanOrEqualTo(2));

    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
  });

  testWidgets('solving records completion, best time and play time', (
    tester,
  ) async {
    await launch(tester);
    await openSunFromHome(tester);
    await tester.pump(const Duration(seconds: 4));

    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 5; c++) {
        if (sun.solution[r][c]) await tester.tapAt(cell(tester, r, c));
      }
    }
    await frames(tester);
    expect(find.text('Puzzle complete!'), findsOneWidget);
    expect(find.textContaining('in 0:00:04'), findsOneWidget);

    await tester.tap(find.text('Back to puzzles'));
    await settle(tester);

    // Puzzle Select shows the completed badge.
    expect(find.byKey(const Key('completed-5x5-003')), findsOneWidget);

    final row = (await tester.runAsync(
      () => database.progress.get('5x5-003'),
    ))!;
    expect(row.state, ProgressState.completed);
    expect(row.bestSeconds, 4);
    expect(row.gridJson, isNull);
    final total = await tester.runAsync(database.progress.totalPlaySeconds);
    expect(total, 4);

    // A completed puzzle is not offered again by the start button, which
    // moves on to a puzzle that is still unsolved.
    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
    expect(startLabel(tester), startsWith('Quick start:'));
    expect(startLabel(tester), isNot(contains('Sun')));
  });

  testWidgets('a puzzle left in progress shows the in-progress badge', (
    tester,
  ) async {
    await launch(tester);
    await openSunFromHome(tester);
    await tester.tapAt(cell(tester, 0, 0));
    await tester.binding.handlePopRoute(); // Android back
    await settle(tester);

    expect(find.byKey(const Key('in-progress-5x5-003')), findsOneWidget);
  });

  testWidgets('opening and leaving without playing saves nothing', (
    tester,
  ) async {
    await launch(tester);
    await openSunFromHome(tester);
    await tester.binding.handlePopRoute(); // Android back
    await settle(tester);

    final row = await tester.runAsync(() => database.progress.get('5x5-003'));
    expect(row, isNull);
    expect(find.byKey(const Key('in-progress-5x5-003')), findsNothing);
  });

  testWidgets('the clock pauses while another screen is on top', (
    tester,
  ) async {
    await launch(tester);
    await openSunFromHome(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(timer(tester), '0:00:02');

    await tester.tap(find.text('Settings'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 10));

    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);
    expect(timer(tester), '0:00:02');

    await tester.pump(const Duration(seconds: 1));
    expect(timer(tester), '0:00:03');

    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
  });

  testWidgets('the clock pauses while the app is in the background', (
    tester,
  ) async {
    await launch(tester);
    await openSunFromHome(tester);
    await tester.pump(const Duration(seconds: 2));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 10));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(timer(tester), '0:00:02');

    await tester.pump(const Duration(seconds: 1));
    expect(timer(tester), '0:00:03');

    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
  });

  testWidgets('replaying a solved puzzle starts blank and keeps the record', (
    tester,
  ) async {
    await launch(tester);
    await tester.runAsync(
      () => database.progress.complete(
        puzzleId: '5x5-003',
        size: 5,
        elapsedSeconds: 30,
        nowMs: 1,
      ),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      PixelGridApp(
        httpClient: emptyRemote(),
        audioBackend: FakeAudioBackend(),
        database: database,
      ),
    );
    await settle(tester);

    await openSunFromHome(tester);
    final game = tester.widget<GameBoard>(find.byType(GameBoard)).game;
    expect(game.isBlank, isTrue);
    expect(timer(tester), '0:00:00');

    await tester.tapAt(cell(tester, 2, 2));
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);

    final row = (await tester.runAsync(
      () => database.progress.get('5x5-003'),
    ))!;
    expect(row.state, ProgressState.completed);
    expect(row.bestSeconds, 30);
    // Replaying a solved puzzle leaves nothing in progress, so the button
    // goes back to offering a fresh start.
    expect(startLabel(tester), startsWith('Quick start:'));
    expect(startLabel(tester), isNot(contains('Sun')));
    // About 3 seconds; the clock can tick once more while leaving.
    expect(
      await tester.runAsync(database.progress.totalPlaySeconds),
      inInclusiveRange(3, 4),
    );
  });
}
