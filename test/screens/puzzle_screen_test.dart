import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';
import 'package:pixelgrid/models/puzzle.dart';
import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/widgets/game_board.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() async {
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pump();
  });
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase database;

  Future<void> openSun(WidgetTester tester) async {
    database = (await tester.runAsync(
      () => AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      ),
    ))!;
    addTearDown(() => tester.runAsync(database.close));
    await tester.pumpWidget(PixelGridApp(database: database));
    await tester.tap(find.text('Play'));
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
  });

  testWidgets('mode toggle switches between fill and mark', (tester) async {
    await openSun(tester);

    expect(find.byIcon(Icons.square), findsOneWidget);
    await tester.tap(find.byKey(const Key('mode-toggle')));
    await tester.pump();
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.byIcon(Icons.square), findsNothing);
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
    await tester.pumpAndSettle();

    expect(find.text('Puzzle complete!'), findsOneWidget);
    expect(find.text('You solved Sun.'), findsOneWidget);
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
    await tester.pumpAndSettle();
    expect(find.text('Puzzle complete!'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Puzzle complete!'), findsNothing);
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
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to puzzles'));
    await tester.pumpAndSettle();

    expect(find.text('Puzzle Select'), findsOneWidget);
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
    await tester.pumpAndSettle();
    expect(find.text('Puzzle complete!'), findsNothing);

    await tester.tapAt(cellPosition(tester, sun, 0, 1)); // remove it
    await tester.pumpAndSettle();
    expect(find.text('Puzzle complete!'), findsOneWidget);
  });
}
