/// Stats for one puzzle size, from completed rows of `puzzle_progress`.
class SizeStats {
  const SizeStats({
    required this.size,
    required this.completed,
    this.fastestSeconds,
    this.averageSeconds,
  });

  final int size;

  /// Number of distinct puzzles of this size that have been solved.
  final int completed;

  /// Lowest best time, or null if nothing is completed.
  final int? fastestSeconds;

  /// Average of each completed puzzle's best time, rounded to the nearest
  /// second, or null if nothing is completed.
  final int? averageSeconds;

  String get sizeLabel => '${size}x$size';
}
