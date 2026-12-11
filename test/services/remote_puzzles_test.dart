import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pixelgrid/models/puzzle_manifest.dart';
import 'package:pixelgrid/providers/puzzle_library_provider.dart';
import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/services/puzzle_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fake_http.dart';

final url = Uri.parse('https://example.com/puzzles.json');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late AppDatabase database;
  late ScriptedClient client;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    client = ScriptedClient(
      (_) async => http.Response(manifestBody({'r-1': 5}), 200),
    );
  });

  tearDown(() => database.close());

  PuzzleRepository repo({Duration timeout = const Duration(seconds: 10)}) =>
      PuzzleRepository(
        client: client,
        cache: database.puzzleCache,
        remoteUrl: url,
        timeout: timeout,
        clock: () => DateTime.fromMillisecondsSinceEpoch(5000),
      );

  void serve(String body, [int status = 200]) =>
      client.respond = (_) async => http.Response(body, status);

  Future<void> expectFailure(
    PuzzleRepository repository,
    String messagePart,
  ) async {
    await expectLater(
      repository.fetchRemote(),
      throwsA(
        isA<RemoteFetchException>().having(
          (e) => e.message,
          'message',
          contains(messagePart),
        ),
      ),
    );
  }

  group('fetchRemote', () {
    test('success parses the manifest and caches it', () async {
      serve(manifestBody({'r-2': 10, 'r-1': 5}));
      final puzzles = await repo().fetchRemote();

      expect(puzzles.map((p) => p.id), ['r-1', 'r-2']); // sorted by size
      expect(client.requests, 1);
      final cached = await database.puzzleCache.readAll();
      expect(cached.map((p) => p.id).toSet(), {'r-1', 'r-2'});
      expect(await database.puzzleCache.fetchedAt(), 5000);
    });

    test('asks for JSON from the configured URL', () async {
      Uri? asked;
      String? accept;
      client.respond = (request) async {
        asked = request.url;
        accept = request.headers['Accept'];
        return http.Response(manifestBody({'r-1': 5}), 200);
      };
      await repo().fetchRemote();
      expect(asked, url);
      expect(accept, 'application/json');
    });

    test('a non-200 status fails and keeps the old cache', () async {
      await repo().fetchRemote(); // caches r-1
      serve('Not found', 404);
      await expectFailure(repo(), '404');
      expect((await database.puzzleCache.readAll()).single.id, 'r-1');
    });

    test('invalid JSON fails and keeps the old cache', () async {
      await repo().fetchRemote();
      serve('{not json');
      await expectFailure(repo(), 'not valid');
      expect((await database.puzzleCache.readAll()).single.id, 'r-1');
    });

    test('a manifest that breaks the rules fails', () async {
      serve(
        jsonEncode({
          'version': 1,
          'puzzles': [
            {
              'id': 'x',
              'name': 'X',
              'solution': ['01', '1'],
            },
          ],
        }),
      );
      await expectFailure(repo(), 'not valid');
    });

    test('duplicate ids in the remote file fail', () async {
      final one = jsonDecode(manifestBody({'dup': 5})) as Map<String, dynamic>;
      final entry = (one['puzzles'] as List).single;
      serve(
        jsonEncode({
          'version': 1,
          'puzzles': [entry, entry],
        }),
      );
      await expectFailure(repo(), 'not valid');
    });

    test('bad UTF-8 fails cleanly', () async {
      client.respond = (_) async =>
          http.Response.bytes([0xff, 0xfe, 0xfd], 200);
      await expectFailure(repo(), 'not valid');
    });

    test('a timeout fails', () async {
      client.respond = (_) => Completer<http.Response>().future; // never
      await expectFailure(
        repo(timeout: const Duration(milliseconds: 50)),
        'too long',
      );
    });

    test('no connection fails', () async {
      client.respond = (_) async => throw const SocketException('offline');
      await expectFailure(repo(), 'No internet');
    });

    test('a client error fails', () async {
      client.respond = (_) async => throw http.ClientException('reset');
      await expectFailure(repo(), 'Could not reach');
    });

    test('a response over the size limit is rejected', () async {
      serve(' ' * (PuzzleRepository.maxResponseBytes + 1));
      await expectFailure(repo(), 'too large');
    });

    test('an empty remote list is a success and empties the cache', () async {
      await repo().fetchRemote();
      serve(jsonEncode({'version': 1, 'puzzles': <Object>[]}));
      expect(await repo().fetchRemote(), isEmpty);
      expect(await database.puzzleCache.readAll(), isEmpty);
    });
  });

  group('configuration', () {
    test('an http URL is rejected', () {
      expect(
        () => PuzzleRepository(
          client: client,
          remoteUrl: Uri.parse('http://example.com/p.json'),
        ),
        throwsArgumentError,
      );
    });

    test('a URL without a client is rejected', () {
      expect(() => PuzzleRepository(remoteUrl: url), throwsArgumentError);
    });

    test('no URL means remote is off', () async {
      final repository = PuzzleRepository();
      expect(repository.hasRemote, isFalse);
      await expectLater(
        repository.fetchRemote(),
        throwsA(isA<RemoteFetchException>()),
      );
    });
  });

  group('cache', () {
    test('round trips puzzles exactly', () async {
      serve(manifestBody({'r-1': 5, 'r-2': 10}));
      final fetched = await repo().fetchRemote();
      final cached = await repo().loadCached();
      expect(cached.map((p) => p.toJson()), fetched.map((p) => p.toJson()));
    });

    test('is empty before any download', () async {
      expect(await repo().loadCached(), isEmpty);
      expect(await database.puzzleCache.fetchedAt(), isNull);
    });

    test('a damaged cache is ignored and cleared', () async {
      await database.db.insert('puzzle_cache', {
        'id': 'bad',
        'size': 5,
        'json': '{"id": "bad"}',
        'fetched_at': 1,
      });
      expect(await repo().loadCached(), isEmpty);
      final rows = await database.db.query('puzzle_cache');
      expect(rows, isEmpty);
    });

    test('readAll applies manifest rules', () async {
      await database.db.insert('puzzle_cache', {
        'id': 'bad',
        'size': 2,
        'json': '{"id":"bad","name":"B","solution":["01","2x"]}',
        'fetched_at': 1,
      });
      await expectLater(
        database.puzzleCache.readAll(),
        throwsA(isA<ManifestFormatException>()),
      );
    });
  });

  group('merge', () {
    test(
      'remote replaces bundled with the same id and adds new ones',
      () async {
        final bundled = await PuzzleRepository().loadBundled();
        final sun = bundled.firstWhere((p) => p.id == '5x5-003');
        serve(manifestBody({'5x5-003': 5, 'r-1': 10}, name: 'New'));
        final remote = await repo().fetchRemote();

        final merged = PuzzleRepository.merge(bundled, remote);
        expect(merged.length, bundled.length + 1);
        final replaced = merged.firstWhere((p) => p.id == '5x5-003');
        expect(replaced.name, 'New 5x5-003');
        expect(replaced.name, isNot(sun.name));
        expect(merged.map((p) => p.size).toList(), [
          ...merged.map((p) => p.size).toList()..sort(),
        ]);
      },
    );
  });

  group('PuzzleLibraryProvider', () {
    PuzzleLibraryProvider provider([Duration? timeout]) =>
        PuzzleLibraryProvider(
          PuzzleRepository(
            client: client,
            cache: database.puzzleCache,
            remoteUrl: url,
            timeout: timeout ?? const Duration(seconds: 10),
          ),
        );

    test('shows bundled puzzles first, then adds remote ones', () async {
      final gate = Completer<void>();
      client.respond = (_) async {
        await gate.future;
        return http.Response(manifestBody({'r-1': 5}), 200);
      };
      final library = provider();
      final loading = library.load();

      // Wait until the bundled list is in and the download has started.
      while (library.isLoading || !library.isRefreshing) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(library.byId('5x5-001'), isNotNull);
      expect(library.byId('r-1'), isNull);

      gate.complete();
      await loading;
      expect(library.isRefreshing, isFalse);
      expect(library.byId('r-1'), isNotNull);
      expect(library.byId('5x5-001'), isNotNull);
      expect(library.remoteError, isNull);
    });

    test('offline with a cache shows bundled plus cached puzzles', () async {
      await repo().fetchRemote(); // fills the cache with r-1
      client.respond = (_) async => throw const SocketException('offline');

      final library = provider();
      await library.load();
      expect(library.byId('r-1'), isNotNull);
      expect(library.byId('5x5-001'), isNotNull);
      expect(library.remoteError, 'No internet connection.');
    });

    test('offline without a cache shows only bundled puzzles', () async {
      client.respond = (_) async => throw const SocketException('offline');
      final library = provider();
      await library.load();
      expect(library.puzzles, isNotEmpty);
      expect(library.puzzles.every((p) => !p.id.startsWith('r-')), isTrue);
      expect(library.remoteError, isNotNull);
      expect(library.error, isNull);
    });

    test('a later successful refresh clears the error', () async {
      client.respond = (_) async => http.Response('down', 503);
      final library = provider();
      await library.load();
      expect(library.remoteError, contains('503'));

      serve(manifestBody({'r-9': 5}));
      await library.refresh();
      expect(library.remoteError, isNull);
      expect(library.byId('r-9'), isNotNull);
    });

    test('a puzzle removed from the server disappears after refresh', () async {
      serve(manifestBody({'r-1': 5, 'r-2': 5}));
      final library = provider();
      await library.load();
      expect(library.byId('r-2'), isNotNull);

      serve(manifestBody({'r-1': 5}));
      await library.refresh();
      expect(library.byId('r-2'), isNull);
      expect(library.byId('r-1'), isNotNull);
    });

    test('overlapping refreshes share one request', () async {
      final gate = Completer<void>();
      client.respond = (_) async {
        await gate.future;
        return http.Response(manifestBody({'r-1': 5}), 200);
      };
      final library = provider();
      final a = library.refresh();
      final b = library.refresh();
      expect(identical(a, b), isTrue);
      gate.complete();
      await a;
      expect(client.requests, 1);
    });

    test('notifies while refreshing and after', () async {
      final library = provider();
      final states = <bool>[];
      library.addListener(() => states.add(library.isRefreshing));
      await library.refresh();
      expect(states, [true, false]);
    });

    test(
      'with remote off, load still works and refresh does nothing',
      () async {
        final library = PuzzleLibraryProvider(PuzzleRepository());
        await library.load();
        expect(library.hasRemote, isFalse);
        expect(library.puzzles, isNotEmpty);
        await library.refresh();
        expect(library.isRefreshing, isFalse);
        expect(library.remoteError, isNull);
      },
    );
  });

  test('the sample remote manifest is valid and its ids are new', () async {
    final file = File('remote/puzzles.json').readAsStringSync();
    final remote = PuzzleManifest.parse(file);
    expect(remote, isNotEmpty);
    final bundled = await PuzzleRepository().loadBundled();
    final bundledIds = bundled.map((p) => p.id).toSet();
    for (final p in remote) {
      expect(bundledIds, isNot(contains(p.id)), reason: p.id);
    }
  });
}
