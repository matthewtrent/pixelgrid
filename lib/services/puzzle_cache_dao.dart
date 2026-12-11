import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/puzzle.dart';
import '../models/puzzle_manifest.dart';

/// The last puzzle list downloaded from the remote manifest, kept in the
/// `puzzle_cache` table so it is available offline.
class PuzzleCacheDao {
  PuzzleCacheDao(this._db);

  final Database _db;

  /// Replaces the whole cache with [puzzles] in one transaction, so a failed
  /// write never leaves half of an old list and half of a new one.
  Future<void> replaceAll(List<Puzzle> puzzles, {required int nowMs}) {
    return _db.transaction((txn) async {
      await txn.delete('puzzle_cache');
      final batch = txn.batch();
      for (final puzzle in puzzles) {
        batch.insert('puzzle_cache', {
          'id': puzzle.id,
          'size': puzzle.size,
          'json': jsonEncode(puzzle.toJson()),
          'fetched_at': nowMs,
        });
      }
      await batch.commit(noResult: true);
    });
  }

  /// The cached puzzles. Rows are checked with the same rules as a manifest,
  /// so a damaged cache throws (a [FormatException] or
  /// [ManifestFormatException]) instead of returning bad puzzles.
  Future<List<Puzzle>> readAll() async {
    final rows = await _db.query('puzzle_cache', columns: ['json']);
    if (rows.isEmpty) return const [];
    final entries = [for (final row in rows) jsonDecode(row['json'] as String)];
    return PuzzleManifest.fromJson({
      'version': PuzzleManifest.supportedVersion,
      'puzzles': entries,
    });
  }

  /// When the cache was last replaced (epoch milliseconds), or null if empty.
  Future<int?> fetchedAt() async {
    final rows = await _db.rawQuery(
      'SELECT MAX(fetched_at) AS t FROM puzzle_cache',
    );
    return rows.first['t'] as int?;
  }

  Future<void> clear() => _db.delete('puzzle_cache');
}
