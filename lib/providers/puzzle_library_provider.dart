import 'package:flutter/foundation.dart';

import '../models/puzzle.dart';
import '../services/puzzle_repository.dart';

/// Holds the puzzle list for the UI, grouped by size.
class PuzzleLibraryProvider extends ChangeNotifier {
  PuzzleLibraryProvider(this._repository);

  final PuzzleRepository _repository;

  List<Puzzle> _puzzles = const [];
  bool _loading = false;
  Object? _error;

  List<Puzzle> get puzzles => _puzzles;
  bool get isLoading => _loading;

  /// Set when loading failed; the list is empty in that case.
  Object? get error => _error;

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
    notifyListeners();
    try {
      _puzzles = await _repository.loadBundled();
    } catch (e) {
      _puzzles = const [];
      _error = e;
    }
    if (_disposed) return;
    _loading = false;
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
