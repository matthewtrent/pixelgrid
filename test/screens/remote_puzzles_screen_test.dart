import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';
import 'package:pixelgrid/services/app_database.dart';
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
  late ScriptedClient client;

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
        database: database,
        audioBackend: FakeAudioBackend(),
        httpClient: client,
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Puzzles'));
    await settle(tester);
  }

  testWidgets('remote puzzles appear next to bundled ones', (tester) async {
    client = ScriptedClient(
      (_) async => http.Response(
        manifestBody({'r-5': 5, 'r-20': 20}, name: 'Remote'),
        200,
      ),
    );
    await launch(tester);

    expect(find.text('Mug'), findsOneWidget);
    expect(find.text('Remote r-5'), findsOneWidget);
    expect(find.byKey(const Key('remote-error')), findsNothing);

    // A new size gets its own section at the bottom, labelled with its size.
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await frames(tester);
    expect(find.text('20x20'), findsNWidgets(2)); // heading and difficulty
    expect(find.text('Remote r-20'), findsOneWidget);
  });

  testWidgets('a failed download shows a banner but keeps the list', (
    tester,
  ) async {
    client = ScriptedClient(
      (_) async => throw const SocketException('offline'),
    );
    await launch(tester);

    expect(find.text('Mug'), findsOneWidget);
    expect(find.byKey(const Key('remote-error')), findsOneWidget);
    expect(find.textContaining('No internet connection.'), findsOneWidget);

    // Dismiss hides it.
    await tester.tap(find.byTooltip('Dismiss'));
    await settle(tester);
    expect(find.byKey(const Key('remote-error')), findsNothing);
    expect(find.text('Mug'), findsOneWidget);
  });

  testWidgets('Retry downloads again and clears the banner', (tester) async {
    client = ScriptedClient((_) async => http.Response('down', 503));
    await launch(tester);
    expect(find.textContaining('(503)'), findsOneWidget);

    client.respond = (_) async =>
        http.Response(manifestBody({'r-1': 5}, name: 'Fresh'), 200);
    await tester.tap(find.text('Retry'));
    await settle(tester);

    expect(find.byKey(const Key('remote-error')), findsNothing);
    expect(find.text('Fresh r-1'), findsOneWidget);
    expect(client.requests, 2);
  });

  testWidgets('pull to refresh downloads again', (tester) async {
    client = ScriptedClient(
      (_) async => http.Response(manifestBody({'r-1': 5}, name: 'Old'), 200),
    );
    await launch(tester);
    expect(find.text('Old r-1'), findsOneWidget);

    client.respond = (_) async =>
        http.Response(manifestBody({'r-2': 5}, name: 'New'), 200);
    await tester.fling(find.text('Mug'), const Offset(0, 400), 1000);
    await settle(tester);
    await settle(tester);

    expect(client.requests, 2);
    expect(find.text('New r-2'), findsOneWidget);
    expect(find.text('Old r-1'), findsNothing);
  });

  testWidgets('a progress bar shows while downloading', (tester) async {
    final gate = Completer<void>();
    client = ScriptedClient((_) async {
      await gate.future;
      return http.Response(manifestBody({'r-1': 5}), 200);
    });
    await launch(tester);
    expect(find.byKey(const Key('remote-refreshing')), findsOneWidget);
    expect(find.text('Mug'), findsOneWidget); // list is usable meanwhile

    gate.complete();
    await settle(tester);
    expect(find.byKey(const Key('remote-refreshing')), findsNothing);
  });

  testWidgets('offline after a good download still shows cached puzzles', (
    tester,
  ) async {
    client = ScriptedClient(
      (_) async => http.Response(manifestBody({'r-1': 5}, name: 'Cached'), 200),
    );
    await launch(tester);
    expect(find.text('Cached r-1'), findsOneWidget);

    // Restart the app with no connection.
    client = ScriptedClient(
      (_) async => throw const SocketException('offline'),
    );
    await tester.pumpWidget(const SizedBox());
    await drain(tester);
    await tester.pumpWidget(
      PixelGridApp(
        database: database,
        audioBackend: FakeAudioBackend(),
        httpClient: client,
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Puzzles'));
    await settle(tester);

    expect(find.text('Cached r-1'), findsOneWidget);
    expect(find.text('Mug'), findsOneWidget);
    expect(find.byKey(const Key('remote-error')), findsOneWidget);
  });
}
