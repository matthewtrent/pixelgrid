import 'package:flutter/foundation.dart';

import '../models/size_stats.dart';
import '../services/progress_dao.dart';

/// One section of the Stats page.
class SizeSection {
  const SizeSection({required this.stats, required this.available});

  final SizeStats stats;

  /// How many puzzles of this size are in the library right now.
  final int available;
}

/// Loads the numbers for the Stats page from the database.
///
/// Sizes come from two places: the puzzle library (so every size has a
/// section even before anything is solved) and the database (so a size whose
/// puzzles are no longer available still shows its history).
class StatsProvider extends ChangeNotifier {
  StatsProvider(this._dao);

  final ProgressDao _dao;

  bool _loading = false;
  bool _loaded = false;
  bool _disposed = false;
  Object? _error;
  Map<int, SizeStats> _bySize = const {};
  int _totalPlaySeconds = 0;

  bool get isLoading => _loading;
  bool get isLoaded => _loaded;
  Object? get error => _error;
  int get totalPlaySeconds => _totalPlaySeconds;

  /// One section per size, smallest first. [librarySizeCounts] maps each size
  /// in the puzzle library to the number of puzzles of that size. It is passed
  /// in, rather than read once at load time, so the page updates if the
  /// library finishes loading after the stats.
  List<SizeSection> sections(Map<int, int> librarySizeCounts) {
    final sizes = {...librarySizeCounts.keys, ..._bySize.keys}.toList()..sort();
    return [
      for (final size in sizes)
        SizeSection(
          stats: _bySize[size] ?? SizeStats(size: size, completed: 0),
          available: librarySizeCounts[size] ?? 0,
        ),
    ];
  }

  /// Reloads from the database.
  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final stats = await _dao.statsBySize();
      final total = await _dao.totalPlaySeconds();
      _bySize = {for (final s in stats) s.size: s};
      _totalPlaySeconds = total;
      _loaded = true;
    } catch (e) {
      _error = e;
    }
    if (_disposed) return;
    _loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
