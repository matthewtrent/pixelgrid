import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelgrid/models/puzzle_manifest.dart';
import 'package:pixelgrid/providers/puzzle_library_provider.dart';
import 'package:pixelgrid/services/puzzle_repository.dart';

/// An in-memory asset bundle for testing the repository's discovery logic.
class FakeBundle extends CachingAssetBundle {
  FakeBundle(this.files);

  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        for (final path in files.keys) path: <Object>[],
      })!;
    }
    final text = files[key];
    if (text == null) throw FlutterError('Unable to load asset: $key');
    final bytes = Uint8List.fromList(utf8.encode(text));
    return ByteData.sublistView(bytes);
  }
}

String manifest(List<Map<String, Object>> puzzles) =>
    jsonEncode({'version': 1, 'puzzles': puzzles});

Map<String, Object> entry(String id, int size) => {
  'id': id,
  'name': id,
  'creator': 'Matthew',
  'solution': List.filled(size, '1' * size),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('bundled assets', () {
    test(
      'every bundled solution has the right dimensions and ids are unique',
      () async {
        final puzzles = await PuzzleRepository().loadBundled();

        expect(puzzles, isNotEmpty);
        expect(puzzles.map((p) => p.id).toSet().length, puzzles.length);
        for (final p in puzzles) {
          expect(p.solution.length, p.size, reason: p.id);
          expect(
            p.solution.every((row) => row.length == p.size),
            isTrue,
            reason: p.id,
          );
          expect(
            p.id.startsWith(p.sizeLabel),
            isTrue,
            reason: '${p.id} id prefix',
          );
        }
      },
    );

    test('contains the three sizes, smallest first', () async {
      final puzzles = await PuzzleRepository().loadBundled();
      expect(puzzles.map((p) => p.size).toSet().toList()..sort(), [5, 10, 15]);
      final sizes = puzzles.map((p) => p.size).toList();
      expect(sizes, [...sizes]..sort());
    });
  });

  group('discovery', () {
    test(
      'finds manifests in any size folder and ignores other files',
      () async {
        final repo = PuzzleRepository(
          bundle: FakeBundle({
            'assets/puzzles/3x3/puzzles.json': manifest([entry('3x3-001', 3)]),
            'assets/puzzles/2x2/puzzles.json': manifest([entry('2x2-001', 2)]),
            'assets/puzzles/2x2/old_nonogram.json': 'not a manifest',
            'assets/audio/music.mp3': 'x',
          }),
        );
        final puzzles = await repo.loadBundled();
        expect(puzzles.map((p) => p.id), ['2x2-001', '3x3-001']);
      },
    );

    test('sorts by size then id', () async {
      final repo = PuzzleRepository(
        bundle: FakeBundle({
          'assets/puzzles/2x2/puzzles.json': manifest([
            entry('b', 2),
            entry('a', 2),
          ]),
        }),
      );
      expect((await repo.loadBundled()).map((p) => p.id), ['a', 'b']);
    });

    test('rejects a duplicate id across manifests', () async {
      final repo = PuzzleRepository(
        bundle: FakeBundle({
          'assets/puzzles/2x2/puzzles.json': manifest([entry('dup', 2)]),
          'assets/puzzles/3x3/puzzles.json': manifest([entry('dup', 3)]),
        }),
      );
      await expectLater(
        repo.loadBundled(),
        throwsA(isA<ManifestFormatException>()),
      );
    });

    test('rejects an invalid manifest', () async {
      final repo = PuzzleRepository(
        bundle: FakeBundle({'assets/puzzles/2x2/puzzles.json': '{}'}),
      );
      await expectLater(
        repo.loadBundled(),
        throwsA(isA<ManifestFormatException>()),
      );
    });
  });

  group('PuzzleLibraryProvider', () {
    test('groups puzzles by size, smallest first', () async {
      final provider = PuzzleLibraryProvider(PuzzleRepository());
      await provider.load();

      expect(provider.isLoading, isFalse);
      expect(provider.error, isNull);
      expect(provider.bySize.keys.toList(), [5, 10, 15]);
      expect(provider.bySize[5]!.map((p) => p.name), [
        'Mug',
        'Small Boat',
        'Sun',
      ]);
      expect(provider.byId('15x15-001')?.name, 'Goblet');
      expect(provider.byId('missing'), isNull);
    });

    test('reports an error and an empty list when loading fails', () async {
      final provider = PuzzleLibraryProvider(
        PuzzleRepository(
          bundle: FakeBundle({'assets/puzzles/2x2/puzzles.json': 'oops'}),
        ),
      );
      await provider.load();

      expect(provider.error, isNotNull);
      expect(provider.puzzles, isEmpty);
      expect(provider.isLoading, isFalse);
    });
  });
}
