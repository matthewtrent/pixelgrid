import 'package:flutter/foundation.dart';

import '../models/puzzle.dart';
import '../services/puzzle_repository.dart';

/// Holds the puzzle list for the UI, grouped by size.
///
/// [load] shows bundled and cached puzzles as soon as they are read, then
/// downloads the remote list in the background with [refresh]. A failed
/// download sets [remoteError] but keeps the list on screen.
class PuzzleLibraryProvider extends ChangeNotifier {
  PuzzleLibraryProvider(this._repository);

  final PuzzleRepository _repository;

  List<Puzzle> _bundled = const [];
  List<Puzzle> _puzzles = const [];
  bool _loading = false;
  Object? _error;
  Future<void>? _refreshing;
  String? _remoteError;
  bool _disposed = false;

  List<Puzzle> get puzzles => _puzzles;

  /// True until the bundled and cached puzzles have been read.
  bool get isLoading => _loading;

  /// Set when the bundled puzzles could not be loaded; the list is empty.
  Object? get error => _error;

  /// True while the remote list is downloading.
  bool get isRefreshing => _refreshing != null;

  /// Why the last download failed, or null if it worked or has not run.
  String? get remoteError => _remoteError;

  bool get hasRemote => _repository.hasRemote;

  /// Puzzles keyed by grid size, smallest size first, each list sorted by id.
  Map<int, List<Puzzle>> get bySize {
    final groups = <int, List<Puzzle>>{};
    for (final puzzle in _puzzles) {
      groups.putIfAbsent(puzzle.size, () => []).add(puzzle);
    }
    final sizes = groups.keys.toList()..sort();
    return {for (final size in sizes) size: groups[size]!};
  }

  Puzzle? byId(String id) {
    for (final puzzle in _puzzles) {
      if (puzzle.id == id) return puzzle;
    }
    return null;
  }

  Future<void> load() async {
    _loading = true;
    _error = null;
    _notify();
    try {
      _bundled = await _repository.loadBundled();
      final cached = await _repository.loadCached();
      _puzzles = PuzzleRepository.merge(_bundled, cached);
    } catch (e) {
      _bundled = const [];
      _puzzles = const [];
      _error = e;
    }
    _loading = false;
    _notify();
    if (_error == null) await refresh();
  }

  /// Downloads the remote list. Calls made while a download is running share
  /// it. Does nothing when remote puzzles are turned off.
  Future<void> refresh() {
    if (!_repository.hasRemote || _disposed) return Future.value();
    final running = _refreshing;
    if (running != null) return running;
    final future = _refresh().whenComplete(() {
      _refreshing = null;
      _notify();
    });
    _refreshing = future;
    _notify();
    return future;
  }

  Future<void> _refresh() async {
    try {
      final remote = await _repository.fetchRemote();
      _puzzles = PuzzleRepository.merge(_bundled, remote);
      _remoteError = null;
    } on RemoteFetchException catch (e) {
      _remoteError = e.message;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
