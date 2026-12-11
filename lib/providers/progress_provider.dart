import 'package:flutter/foundation.dart';

import '../models/puzzle_progress.dart';
import '../services/progress_dao.dart';

/// What happened when a puzzle was completed.
class CompletionResult {
  const CompletionResult({
    required this.elapsedSeconds,
    required this.bestSeconds,
    required this.isNewBest,
    required this.saved,
  });

  final int elapsedSeconds;

  /// The fastest time for this puzzle, including this one.
  final int bestSeconds;

  /// True if this time beat an earlier completion. False for a first solve.
  final bool isNewBest;

  /// Completes when the result is written to the database.
  final Future<void> saved;
}

/// In-memory copy of `puzzle_progress`, so the UI can read it synchronously.
/// Writes update memory first, then the database.
class ProgressProvider extends ChangeNotifier {
  ProgressProvider(this._dao, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ProgressDao _dao;
  final DateTime Function() _clock;

  Map<String, PuzzleProgress> _byId = const {};
  int _totalPlaySeconds = 0;

  /// Seconds played across all puzzles, kept in step with the database.
  int get totalPlaySeconds => _totalPlaySeconds;

  void _addPlayed(int seconds) {
    if (seconds > 0) _totalPlaySeconds += seconds;
  }

  int _nowMs() => _clock().millisecondsSinceEpoch;

  bool _disposed = false;

  Future<void> load() async {
    final rows = await _dao.all();
    final total = await _dao.totalPlaySeconds();
    if (_disposed) return;
    _byId = {for (final row in rows) row.puzzleId: row};
    _totalPlaySeconds = total;
    notifyListeners();
  }

  /// A puzzle screen saves once more when it is disposed. If the whole app is
  /// being torn down this provider may already be gone, but the database
  /// write should still happen, so only the notification is skipped.
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  PuzzleProgress? of(String puzzleId) => _byId[puzzleId];

  bool isCompleted(String puzzleId) => _byId[puzzleId]?.isCompleted ?? false;

  bool isInProgress(String puzzleId) => _byId[puzzleId]?.isInProgress ?? false;

  int? bestSeconds(String puzzleId) => _byId[puzzleId]?.bestSeconds;

  /// Id of the unfinished puzzle played most recently, or null.
  String? get resumePuzzleId {
    PuzzleProgress? latest;
    for (final progress in _byId.values) {
      if (!progress.isInProgress) continue;
      if (latest == null ||
          (progress.lastPlayedAt ?? 0) > (latest.lastPlayedAt ?? 0)) {
        latest = progress;
      }
    }
    return latest?.puzzleId;
  }

  Future<void> saveInProgress({
    required String puzzleId,
    required int size,
    required String gridJson,
    required int elapsedSeconds,
    int playedSeconds = 0,
  }) {
    final now = _nowMs();
    _addPlayed(playedSeconds);
    final existing = _byId[puzzleId];
    // A completed puzzle stays completed, as in the database.
    if (existing == null || existing.isInProgress) {
      _byId = {
        ..._byId,
        puzzleId: PuzzleProgress(
          puzzleId: puzzleId,
          size: size,
          state: ProgressState.inProgress,
          gridJson: gridJson,
          elapsedSeconds: elapsedSeconds,
          lastPlayedAt: now,
        ),
      };
    }
    _notify();
    return _dao.saveInProgress(
      puzzleId: puzzleId,
      size: size,
      gridJson: gridJson,
      elapsedSeconds: elapsedSeconds,
      nowMs: now,
      playedSeconds: playedSeconds,
    );
  }

  CompletionResult completePuzzle({
    required String puzzleId,
    required int size,
    required int elapsedSeconds,
    int playedSeconds = 0,
  }) {
    final now = _nowMs();
    _addPlayed(playedSeconds);
    final previousBest = _byId[puzzleId]?.bestSeconds;
    final isNewBest = previousBest != null && elapsedSeconds < previousBest;
    final best = previousBest == null || elapsedSeconds < previousBest
        ? elapsedSeconds
        : previousBest;
    _byId = {
      ..._byId,
      puzzleId: PuzzleProgress(
        puzzleId: puzzleId,
        size: size,
        state: ProgressState.completed,
        elapsedSeconds: elapsedSeconds,
        bestSeconds: best,
        completedAt: now,
        lastPlayedAt: now,
      ),
    };
    _notify();
    final saved = _dao.complete(
      puzzleId: puzzleId,
      size: size,
      elapsedSeconds: elapsedSeconds,
      nowMs: now,
      playedSeconds: playedSeconds,
    );
    return CompletionResult(
      elapsedSeconds: elapsedSeconds,
      bestSeconds: best,
      isNewBest: isNewBest,
      saved: saved,
    );
  }

  /// Records play time that does not change a puzzle row.
  Future<void> addPlayTime(int seconds) {
    _addPlayed(seconds);
    if (seconds > 0) _notify();
    return _dao.addPlayTime(seconds);
  }
}
