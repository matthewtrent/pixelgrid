import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';

import '../helpers/fake_audio_backend.dart';
import '../helpers/fake_http.dart';

import 'package:pixelgrid/models/puzzle.dart';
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
  await tester.runAsync(() async {
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pump();
  });
  await frames(tester);
}

void main() {
  setUpAll(sqfliteFfiInit);
  setUp(rootBundle.clear);

  late AppDatabase database;

  /// Starts the app on an empty database, leaving it on Home.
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
  }

  Future<void> openSun(WidgetTester tester) async {
    await launch(tester);
    await tester.tap(find.text('Puzzles'));
    await settle(tester);
    await tester.tap(find.text('Sun'));
    await settle(tester);
  }

  Offset cellPosition(WidgetTester tester, Puzzle puzzle, int r, int c) {
    final finder = find.byKey(GameBoard.boardKey);
    final geometry = BoardGeometry.fit(puzzle, tester.getSize(finder));
    return tester.getTopLeft(finder) + geometry.cellCenter(r, c);
  }

  // The Sun puzzle from assets/puzzles/5x5/puzzles.json.
  final sun = Puzzle(
    id: '5x5-003',
    name: 'Sun',
    creator: 'Matthew',
    solution: [
      for (final row in ['10101', '01110', '11011', '01110', '10101'])
        [for (final ch in row.split('')) ch == '1'],
    ],
  );

  testWidgets('shows the name, creator, clues board and mode toggle', (
    tester,
  ) async {
    await openSun(tester);

    expect(find.text('Sun'), findsOneWidget);
    expect(find.text('Creator: Matthew'), findsOneWidget);
    expect(find.byKey(GameBoard.boardKey), findsOneWidget);
    expect(find.byKey(const Key('mode-toggle')), findsOneWidget);

    await drain(tester);
  });

  testWidgets('the mode toggle and creator sit just below the board', (
    tester,
  ) async {
    // A tall screen leaves slack under the board, which is exactly where a
    // gap between the grid and the controls would open up.
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await openSun(tester);

    final boardBottom = tester.getBottomLeft(find.byKey(GameBoard.boardKey)).dy;
    final toggleTop = tester
        .getTopLeft(find.byKey(const Key('mode-toggle')))
        .dy;
    final creatorTop = tester.getTopLeft(find.text('Creator: Matthew')).dy;

    // 16 of that is the deliberate gap; the rest would be slack.
    expect(toggleTop - boardBottom, inInclusiveRange(0, 32));
    expect(creatorTop, greaterThan(boardBottom));
    expect(creatorTop - boardBottom, lessThan(48));

    await drain(tester);
  });

  testWidgets('mode toggle switches between fill and mark', (tester) async {
    await openSun(tester);

    expect(find.byIcon(Icons.square), findsOneWidget);
    await tester.tap(find.byKey(const Key('mode-toggle')));
    await tester.pump();
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.byIcon(Icons.square), findsNothing);

    await drain(tester);
  });

  testWidgets('solving the puzzle shows the completion dialog', (tester) async {
    await openSun(tester);

    expect(find.text('Puzzle complete!'), findsNothing);
    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 5; c++) {
        if (sun.solution[r][c]) {
          await tester.tapAt(cellPosition(tester, sun, r, c));
        }
      }
    }
    await frames(tester);

    expect(find.text('Puzzle complete!'), findsOneWidget);
    expect(find.textContaining('You solved Sun in 0:00:'), findsOneWidget);

    await drain(tester);
  });

  testWidgets('Close dismisses the completion dialog', (tester) async {
    await openSun(tester);

    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 5; c++) {
        if (sun.solution[r][c]) {
          await tester.tapAt(cellPosition(tester, sun, r, c));
        }
      }
    }
    await frames(tester);
    expect(find.text('Puzzle complete!'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await frames(tester);
    expect(find.text('Puzzle complete!'), findsNothing);

    await drain(tester);
  });

  testWidgets('Back to puzzles returns to Puzzle Select', (tester) async {
    await openSun(tester);

    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 5; c++) {
        if (sun.solution[r][c]) {
          await tester.tapAt(cellPosition(tester, sun, r, c));
        }
      }
    }
    await frames(tester);
    await tester.tap(find.text('Back to puzzles'));
    await frames(tester);

    expect(find.text('Puzzle Select'), findsOneWidget);

    await drain(tester);
  });

  testWidgets('Back to puzzles reaches Puzzle Select from a quick start', (
    tester,
  ) async {
    // Mug from assets/puzzles/5x5/puzzles.json, the puzzle Home's start
    // button offers on a fresh install.
    final mug = Puzzle(
      id: '5x5-001',
      name: 'Mug',
      creator: 'Matthew',
      solution: [
        for (final row in ['11100', '11111', '11101', '11111', '11100'])
          [for (final ch in row.split('')) ch == '1'],
      ],
    );

    await launch(tester);
    await settle(tester);
    // Opened straight from Home, so there is no Puzzle Select underneath
    // for the dialog to pop back to.
    await tester.tap(find.byKey(const Key('quick-start')));
    await settle(tester);
    expect(find.text('Mug'), findsOneWidget);

    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 5; c++) {
        if (mug.solution[r][c]) {
          await tester.tapAt(cellPosition(tester, mug, r, c));
        }
      }
    }
    await frames(tester);
    expect(find.text('Puzzle complete!'), findsOneWidget);

    await tester.tap(find.text('Back to puzzles'));
    await settle(tester);

    expect(find.text('Puzzle Select'), findsOneWidget);
    expect(find.byKey(const Key('completed-5x5-001')), findsOneWidget);

    // The solved puzzle was replaced rather than stacked on, so Android
    // back leads to Home and not into the puzzle again.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('PixelGrid'), findsOneWidget);

    await drain(tester);
  });

  testWidgets('an extra filled cell does not complete the puzzle', (
    tester,
  ) async {
    await openSun(tester);

    await tester.tapAt(cellPosition(tester, sun, 0, 1)); // not in the solution
    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 5; c++) {
        if (sun.solution[r][c]) {
          await tester.tapAt(cellPosition(tester, sun, r, c));
        }
      }
    }
    await frames(tester);
    expect(find.text('Puzzle complete!'), findsNothing);

    await tester.tapAt(cellPosition(tester, sun, 0, 1)); // remove it
    await frames(tester);
    expect(find.text('Puzzle complete!'), findsOneWidget);

    await drain(tester);
  });
}
