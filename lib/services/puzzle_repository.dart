import 'package:flutter/services.dart';

import '../models/puzzle.dart';
import '../models/puzzle_manifest.dart';

/// Loads puzzles. Task 10 adds the remote source and the database cache.
class PuzzleRepository {
  PuzzleRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  /// One manifest per size folder, e.g. `assets/puzzles/5x5/puzzles.json`.
  /// Matching by pattern means a new size folder is picked up automatically.
  static final _manifestPattern = RegExp(
    r'^assets/puzzles/[^/]+/puzzles\.json$',
  );

  /// Reads every bundled manifest. Returns puzzles sorted by size, then id.
  ///
  /// Throws [ManifestFormatException] if a manifest is invalid or the same id
  /// appears in two manifests.
  Future<List<Puzzle>> loadBundled() async {
    final assets = await AssetManifest.loadFromAssetBundle(_bundle);
    final paths = assets.listAssets().where(_manifestPattern.hasMatch).toList()
      ..sort();

    final puzzles = <Puzzle>[];
    final seen = <String, String>{};
    for (final path in paths) {
      final parsed = PuzzleManifest.parse(await _bundle.loadString(path));
      for (final puzzle in parsed) {
        final other = seen[puzzle.id];
        if (other != null) {
          throw ManifestFormatException(
            'Duplicate puzzle id "${puzzle.id}" in $path and $other.',
          );
        }
        seen[puzzle.id] = path;
        puzzles.add(puzzle);
      }
    }
    puzzles.sort((a, b) {
      final bySize = a.size.compareTo(b.size);
      return bySize != 0 ? bySize : a.id.compareTo(b.id);
    });
    return puzzles;
  }
}
