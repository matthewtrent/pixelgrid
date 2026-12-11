import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';
import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/services/puzzle_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fake_audio_backend.dart';
import '../helpers/fake_http.dart';

/// An asset bundle with no puzzle manifests in it, so the library loads
/// successfully but ends up empty.
class EmptyBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    throw FlutterError('Unable to load asset: $key');
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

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

  /// The app with no bundled puzzles and no remote, so the library is empty.
  Widget appWithNoPuzzles() => PixelGridApp(
    database: database,
    audioBackend: FakeAudioBackend(),
    repository: PuzzleRepository(bundle: EmptyBundle()),
  );

  /// Lets the database work the app starts on launch finish, so it does not
  /// run on against a closed database after the test ends.
  Future<void> drain(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
  }

  testWidgets('the card and its buttons are there while puzzles load', (
    tester,
  ) async {
    await openDb(tester);
    // A single pump catches the first frame, before loading has finished.
    await tester.pumpWidget(appWithNoPuzzles());

    expect(find.byKey(const Key('home-summary')), findsOneWidget);
    expect(find.byKey(const Key('home-stats-loading')), findsOneWidget);
    // Every route off Home is a button in the card, so they must be usable
    // even before the puzzle list arrives.
    for (final label in ['Puzzles', 'Stats', 'Settings', 'How to Play']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    await drain(tester);
  });

  testWidgets('an empty library still leaves every route off Home', (
    tester,
  ) async {
    await openDb(tester);
    await tester.pumpWidget(appWithNoPuzzles());
    await drain(tester);

    expect(find.byKey(const Key('home-summary')), findsOneWidget);
    expect(find.byKey(const Key('home-stats-empty')), findsOneWidget);
    expect(find.text('No puzzles available.'), findsOneWidget);
    for (final label in ['Puzzles', 'Stats', 'Settings', 'How to Play']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    // With nothing to play, the start button is disabled rather than absent.
    final start = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('quick-start')),
    );
    expect(start.onPressed, isNull);
  });

  group('layout', () {
    /// The app with the real bundled puzzles and no network.
    Widget app() => PixelGridApp(
      database: database,
      audioBackend: FakeAudioBackend(),
      httpClient: emptyRemote(),
    );

    testWidgets('every action is inside the card, in order', (tester) async {
      await openDb(tester);
      await tester.pumpWidget(app());
      await drain(tester);

      final card = find.byKey(const Key('home-summary'));
      final labels = ['Puzzles', 'Stats', 'Settings', 'How to Play'];
      for (final label in labels) {
        expect(
          find.descendant(of: card, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      expect(
        find.descendant(
          of: card,
          matching: find.byKey(const Key('quick-start')),
        ),
        findsOneWidget,
      );

      // Start, Puzzles, then Stats and Settings sharing a row, then How to
      // Play.
      final startY = tester.getTopLeft(find.byKey(const Key('quick-start'))).dy;
      final puzzlesY = tester.getTopLeft(find.text('Puzzles')).dy;
      final statsY = tester.getTopLeft(find.text('Stats')).dy;
      final settingsY = tester.getTopLeft(find.text('Settings')).dy;
      final howToY = tester.getTopLeft(find.text('How to Play')).dy;

      expect(startY, lessThan(puzzlesY));
      expect(puzzlesY, lessThan(statsY));
      expect(statsY, settingsY);
      expect(statsY, lessThan(howToY));
      expect(
        tester.getTopLeft(find.text('Stats')).dx,
        lessThan(tester.getTopLeft(find.text('Settings')).dx),
      );
    });

    testWidgets('the group is centred when it fits, with no dead band', (
      tester,
    ) async {
      await openDb(tester);
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(app());
      await drain(tester);

      // Nothing to scroll: everything fits on one screen.
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      expect(position.maxScrollExtent, 0);

      // The title and the card sit together in the middle, rather than the
      // card floating with the actions pinned to the bottom edge.
      final title = tester.getRect(find.text('PixelGrid'));
      final card = tester.getRect(find.byKey(const Key('home-summary')));
      expect(card.top - title.bottom, lessThan(60));
      final gapAbove = title.top;
      final gapBelow = 900 - card.bottom;
      expect((gapAbove - gapBelow).abs(), lessThan(40));
    });

    testWidgets('nothing overflows on a narrow phone with large text', (
      tester,
    ) async {
      await openDb(tester);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: app(),
        ),
      );
      await drain(tester);

      expect(tester.takeException(), isNull);
      // The content really is taller than this viewport, so the assertion
      // above is about overflow being absorbed by scrolling rather than
      // about everything happening to fit.
      final scrollable = find.byType(Scrollable);
      expect(scrollable, findsOneWidget);
      final position = tester.state<ScrollableState>(scrollable).position;
      expect(position.maxScrollExtent, greaterThan(0));

      await tester.drag(
        find.byType(SingleChildScrollView),
        Offset(0, -position.maxScrollExtent),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('How to Play'), findsOneWidget);
    });
  });
}
