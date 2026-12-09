import 'package:sqflite/sqflite.dart';

import '../models/puzzle_progress.dart';
import '../models/size_stats.dart';

/// Reads and writes `puzzle_progress`, and the total play time kept in the
/// `settings` table.
///
/// A completed puzzle stays completed. Replaying one does not write an
/// in-progress row, so [saveInProgress] never overwrites a completed row.
///
/// Each write is one batch: `INSERT OR IGNORE` to make sure the row exists,
/// then `UPDATE`. A batch runs atomically in a single round trip. This avoids
/// UPSERT syntax, which the SQLite on older Android versions lacks.
class ProgressDao {
  ProgressDao(this._db);

  final Database _db;

  /// Settings-table key holding the total seconds played across all puzzles.
  static const totalPlaySecondsKey = 'total_play_seconds';

  static const _inProgress = 'in_progress';
  static const _completed = 'completed';

  Future<List<PuzzleProgress>> all() async {
    final rows = await _db.query('puzzle_progress');
    return rows.map(PuzzleProgress.fromRow).toList();
  }

  Future<PuzzleProgress?> get(String puzzleId) async {
    final rows = await _db.query(
      'puzzle_progress',
      where: 'puzzle_id = ?',
      whereArgs: [puzzleId],
      limit: 1,
    );
    return rows.isEmpty ? null : PuzzleProgress.fromRow(rows.first);
  }

  /// The unfinished puzzle played most recently, or null.
  Future<PuzzleProgress?> latestInProgress() async {
    final rows = await _db.query(
      'puzzle_progress',
      where: 'state = ?',
      whereArgs: [_inProgress],
      orderBy: 'last_played_at DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : PuzzleProgress.fromRow(rows.first);
  }

  Future<int> totalPlaySeconds() async {
    final rows = await _db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [totalPlaySecondsKey],
    );
    return rows.isEmpty ? 0 : int.tryParse(rows.first['value'] as String) ?? 0;
  }

  /// Completed count, fastest and average best time for each size that has at
  /// least one completed puzzle, smallest size first.
  ///
  /// Average is over each puzzle's best time, so replaying one puzzle many
  /// times does not skew it.
  Future<List<SizeStats>> statsBySize() async {
    final rows = await _db.rawQuery(
      'SELECT size, COUNT(*) AS completed, MIN(best_seconds) AS fastest, '
      'AVG(best_seconds) AS average '
      'FROM puzzle_progress WHERE state = ? '
      'GROUP BY size ORDER BY size',
      [_completed],
    );
    return [
      for (final row in rows)
        SizeStats(
          size: row['size'] as int,
          completed: row['completed'] as int,
          fastestSeconds: row['fastest'] as int?,
          averageSeconds: (row['average'] as num?)?.round(),
        ),
    ];
  }

  /// Saves the grid and time of an unfinished puzzle. Does nothing to a
  /// completed row, apart from adding [playedSeconds] to the total.
  Future<void> saveInProgress({
    required String puzzleId,
    required int size,
    required String gridJson,
    required int elapsedSeconds,
    required int nowMs,
    int playedSeconds = 0,
  }) async {
    final batch = _db.batch()
      ..rawInsert(
        'INSERT OR IGNORE INTO puzzle_progress '
        '(puzzle_id, size, state, elapsed_seconds) VALUES (?, ?, ?, 0)',
        [puzzleId, size, _inProgress],
      )
      ..rawUpdate(
        'UPDATE puzzle_progress '
        'SET grid_json = ?, elapsed_seconds = ?, last_played_at = ? '
        'WHERE puzzle_id = ? AND state = ?',
        [gridJson, elapsedSeconds, nowMs, puzzleId, _inProgress],
      );
    _addPlayTime(batch, playedSeconds);
    await batch.commit(noResult: true);
  }

  /// Marks a puzzle completed. The best time only changes if this one is
  /// faster.
  Future<void> complete({
    required String puzzleId,
    required int size,
    required int elapsedSeconds,
    required int nowMs,
    int playedSeconds = 0,
  }) async {
    final batch = _db.batch()
      ..rawInsert(
        'INSERT OR IGNORE INTO puzzle_progress '
        '(puzzle_id, size, state, elapsed_seconds) VALUES (?, ?, ?, 0)',
        [puzzleId, size, _completed],
      )
      ..rawUpdate(
        'UPDATE puzzle_progress SET '
        'size = ?, state = ?, grid_json = NULL, elapsed_seconds = ?, '
        'best_seconds = CASE WHEN best_seconds IS NULL OR ? < best_seconds '
        'THEN ? ELSE best_seconds END, '
        'completed_at = ?, last_played_at = ? '
        'WHERE puzzle_id = ?',
        [
          size,
          _completed,
          elapsedSeconds,
          elapsedSeconds,
          elapsedSeconds,
          nowMs,
          nowMs,
          puzzleId,
        ],
      );
    _addPlayTime(batch, playedSeconds);
    await batch.commit(noResult: true);
  }

  /// Adds time spent without changing any puzzle row, for example while
  /// replaying a puzzle that is already completed.
  Future<void> addPlayTime(int seconds) async {
    if (seconds <= 0) return;
    final batch = _db.batch();
    _addPlayTime(batch, seconds);
    await batch.commit(noResult: true);
  }

  void _addPlayTime(Batch batch, int seconds) {
    if (seconds <= 0) return;
    batch
      ..rawInsert(
        "INSERT OR IGNORE INTO settings (key, value) VALUES (?, '0')",
        [totalPlaySecondsKey],
      )
      ..rawUpdate(
        'UPDATE settings SET value = CAST(CAST(value AS INTEGER) + ? AS TEXT) '
        'WHERE key = ?',
        [seconds, totalPlaySecondsKey],
      );
  }
}
