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
  }

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      PixelGridApp(
        httpClient: emptyRemote(),
        audioBackend: FakeAudioBackend(),
        database: database,
      ),
    );
    await settle(tester);
  }

  String value(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;

  testWidgets('with no data every size shows zero and dashes', (tester) async {
    await launch(tester);
    await start(tester);

    await tester.tap(find.text('Stats'));
    await settle(tester);

    expect(find.text('5x5'), findsOneWidget);
    expect(find.text('10x10'), findsOneWidget);
    expect(find.text('15x15'), findsOneWidget);
    expect(value(tester, 'stat-total-time'), '0:00');
    expect(value(tester, 'stat-5-completed'), '0 / 3');
    expect(value(tester, 'stat-5-fastest'), '–');
    expect(value(tester, 'stat-5-average'), '–');
    expect(value(tester, 'stat-10-completed'), '0 / 1');
    expect(value(tester, 'stat-15-completed'), '0 / 1');
  });

  testWidgets('shows completed puzzles of two sizes', (tester) async {
    await launch(tester);
    await tester.runAsync(() async {
      final dao = database.progress;
      await dao.complete(
        puzzleId: '5x5-001',
        size: 5,
        elapsedSeconds: 30,
        nowMs: 1,
        playedSeconds: 30,
      );
      await dao.complete(
        puzzleId: '5x5-002',
        size: 5,
        elapsedSeconds: 51,
        nowMs: 2,
        playedSeconds: 51,
      );
      await dao.complete(
        puzzleId: '10x10-001',
        size: 10,
        elapsedSeconds: 3725,
        nowMs: 3,
        playedSeconds: 3725,
      );
    });
    await start(tester);

    await tester.tap(find.text('Stats'));
    await settle(tester);

    expect(value(tester, 'stat-5-completed'), '2 / 3');
    expect(value(tester, 'stat-5-fastest'), '0:30');
    expect(value(tester, 'stat-5-average'), '0:41'); // 40.5 rounds up
    expect(value(tester, 'stat-10-completed'), '1 / 1');
    expect(value(tester, 'stat-10-fastest'), '1:02:05');
    expect(value(tester, 'stat-15-completed'), '0 / 1');
    expect(value(tester, 'stat-15-fastest'), '–');
    expect(value(tester, 'stat-total-time'), '1:03:26'); // 3806 s
  });

  testWidgets('solving a puzzle updates Stats', (tester) async {
    await launch(tester);
    await start(tester);

    // Before: nothing solved.
    await tester.tap(find.text('Stats'));
    await settle(tester);
    expect(value(tester, 'stat-5-completed'), '0 / 3');
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);

    // Solve Sun in about 7 seconds.
    await tester.tap(find.text('Puzzles'));
    await settle(tester);
    await tester.tap(find.text('Sun'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 7));
    final board = find.byKey(GameBoard.boardKey);
    final geometry = BoardGeometry.fit(sun, tester.getSize(board));
    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 5; c++) {
        if (sun.solution[r][c]) {
          await tester.tapAt(
            tester.getTopLeft(board) + geometry.cellCenter(r, c),
          );
        }
      }
    }
    await frames(tester);
    await tester.tap(find.text('Close'));
    await settle(tester);

    // Open Stats from the puzzle screen's bottom bar.
    await tester.tap(find.text('Stats'));
    await settle(tester);
    expect(value(tester, 'stat-5-completed'), '1 / 3');
    expect(value(tester, 'stat-5-fastest'), '0:07');
    expect(value(tester, 'stat-5-average'), '0:07');
    expect(value(tester, 'stat-total-time'), '0:07');

    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.home));
    await settle(tester);
  });
}
