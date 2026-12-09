enum ProgressState {
  inProgress('in_progress'),
  completed('completed');

  const ProgressState(this.dbValue);

  /// The value stored in `puzzle_progress.state`.
  final String dbValue;

  static ProgressState fromDb(String value) =>
      ProgressState.values.firstWhere((s) => s.dbValue == value);
}

/// One row of the `puzzle_progress` table.
class PuzzleProgress {
  const PuzzleProgress({
    required this.puzzleId,
    required this.size,
    required this.state,
    this.gridJson,
    this.elapsedSeconds = 0,
    this.bestSeconds,
    this.completedAt,
    this.lastPlayedAt,
  });

  final String puzzleId;
  final int size;
  final ProgressState state;

  /// Saved grid while in progress. Null once completed.
  final String? gridJson;

  /// Time on the current attempt, or the time of the last completion.
  final int elapsedSeconds;

  /// Fastest completion, null until completed.
  final int? bestSeconds;

  /// Epoch milliseconds.
  final int? completedAt;

  /// Epoch milliseconds.
  final int? lastPlayedAt;

  bool get isCompleted => state == ProgressState.completed;
  bool get isInProgress => state == ProgressState.inProgress;

  factory PuzzleProgress.fromRow(Map<String, Object?> row) => PuzzleProgress(
    puzzleId: row['puzzle_id'] as String,
    size: row['size'] as int,
    state: ProgressState.fromDb(row['state'] as String),
    gridJson: row['grid_json'] as String?,
    elapsedSeconds: row['elapsed_seconds'] as int,
    bestSeconds: row['best_seconds'] as int?,
    completedAt: row['completed_at'] as int?,
    lastPlayedAt: row['last_played_at'] as int?,
  );
}
