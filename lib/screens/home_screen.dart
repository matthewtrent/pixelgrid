import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/puzzle.dart';
import '../models/time_format.dart';
import '../providers/progress_provider.dart';
import '../providers/puzzle_library_provider.dart';

import 'how_to_play_screen.dart';
import 'puzzle_screen.dart';
import 'puzzle_select_screen.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';

void _open(BuildContext context, Widget screen) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
}

/// What the single start button on Home should do.
///
/// Home used to offer three ways into a board: Play, Resume and Quick start.
/// Resume's target (the unfinished puzzle played most recently) was always
/// one of Quick start's candidates (any puzzle not yet solved), so the two
/// are resolved here into one target, and Play is left to open the full list.
class HomeTarget {
  const HomeTarget({required this.puzzle, required this.isResume});

  /// The puzzle the button opens.
  final Puzzle puzzle;

  /// True when [puzzle] was left unfinished, so the button carries on with it
  /// rather than starting it from scratch.
  final bool isResume;

  /// The target for the current progress and puzzle list, or null when every
  /// puzzle is solved (the button is then disabled).
  static HomeTarget? resolve(
    ProgressProvider progress,
    PuzzleLibraryProvider library,
  ) => select(
    puzzles: library.puzzles,
    resumeId: progress.resumePuzzleId,
    isCompleted: progress.isCompleted,
    isInProgress: progress.isInProgress,
  );

  /// The provider-free core of [resolve], kept separate so it can be tested
  /// without a database.
  ///
  /// An unfinished puzzle wins, because carrying on with what the player had
  /// open is almost always what they want. [resumeId] can name a puzzle that
  /// is no longer in the list (it was dropped from the remote manifest), so
  /// the first unsolved puzzle is the fallback.
  static HomeTarget? select({
    required List<Puzzle> puzzles,
    required String? resumeId,
    required bool Function(String id) isCompleted,
    required bool Function(String id) isInProgress,
  }) {
    if (resumeId != null) {
      for (final puzzle in puzzles) {
        if (puzzle.id == resumeId) {
          return HomeTarget(puzzle: puzzle, isResume: true);
        }
      }
    }
    for (final puzzle in puzzles) {
      if (!isCompleted(puzzle.id)) {
        // Another unfinished puzzle can still be reached here when the most
        // recent one has gone from the list, so the label is decided by this
        // puzzle's own state rather than by which branch found it.
        return HomeTarget(puzzle: puzzle, isResume: isInProgress(puzzle.id));
      }
    }
    return null;
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final progress = context.watch<ProgressProvider>();
    final library = context.watch<PuzzleLibraryProvider>();

    // The one puzzle the start button opens: whatever was left unfinished,
    // or else the first one not yet solved. Null once everything is solved.
    final target = HomeTarget.resolve(progress, library);

    final textTheme = Theme.of(context).textTheme;
    // Title and card are one group, so there is no dead band between them.
    // Center sizes the scroll view to its content, which keeps the group in
    // the middle on a tall screen and lets it scroll on a short one.
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'PixelGrid',
                  style: textTheme.displayMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  'Nonogram puzzles',
                  style: textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                _SummaryCard(
                  progress: progress,
                  library: library,
                  target: target,
                  onStart: target == null
                      ? null
                      : () =>
                            _open(context, PuzzleScreen(puzzle: target.puzzle)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The stats and every action on Home: start, Play, Stats, Settings and How
/// to Play.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.progress,
    required this.library,
    required this.target,
    required this.onStart,
  });

  final ProgressProvider progress;
  final PuzzleLibraryProvider library;

  /// The puzzle the start button opens, or null when all are solved.
  final HomeTarget? target;
  final VoidCallback? onStart;

  /// The numbers at the top of the card. While the library is loading, or if
  /// it came back empty, only a placeholder is shown: the card itself still
  /// has to be built, because every way off this screen is a button inside
  /// it.
  Widget _stats(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final all = library.puzzles;

    if (library.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: CircularProgressIndicator(key: Key('home-stats-loading')),
        ),
      );
    }
    if (all.isEmpty) {
      return Text(
        'No puzzles available.',
        key: const Key('home-stats-empty'),
        style: textTheme.titleMedium,
      );
    }

    final solved = all.where((p) => progress.isCompleted(p.id)).length;
    final groups = library.bySize;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Solved $solved of ${all.length}',
          key: const Key('home-solved'),
          style: textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        for (final entry in groups.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${entry.value.first.difficulty} '
                    '(${entry.value.first.sizeLabel})',
                  ),
                ),
                Text(
                  '${entry.value.where((p) => progress.isCompleted(p.id)).length}'
                  ' / ${entry.value.length}',
                  key: Key('home-solved-${entry.key}'),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        Row(
          children: [
            const Expanded(child: Text('Time played')),
            Text(
              formatDuration(progress.totalPlaySeconds),
              key: const Key('home-time'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final start = target;
    // One button covers both carrying on and starting fresh, so the label
    // has to say which it is about to do.
    final startLabel = switch (start) {
      null => 'All puzzles solved!',
      HomeTarget(isResume: true, :final puzzle) =>
        'Continue: ${puzzle.name} (${puzzle.sizeLabel})',
      HomeTarget(:final puzzle) =>
        'Quick start: ${puzzle.name} (${puzzle.sizeLabel})',
    };

    return Card(
      key: const Key('home-summary'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _stats(context),
            const Divider(height: 32),
            // Starting a puzzle is the point of the screen, so it comes
            // first and is the only filled-tonal button.
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                key: const Key('quick-start'),
                onPressed: onStart,
                icon: Icon(
                  start?.isResume ?? false ? Icons.play_arrow : Icons.bolt,
                ),
                label: Text(startLabel, overflow: TextOverflow.ellipsis),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => _open(context, const PuzzleSelectScreen()),
                child: const Text('Puzzles'),
              ),
            ),
            const SizedBox(height: 12),
            // Stats and Settings are short enough to share a row. How to
            // Play is not, and a third Expanded cell clipped its label on a
            // narrow phone, so it gets a row of its own.
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _open(context, const StatsScreen()),
                    child: const Text(
                      'Stats',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _open(context, const SettingsScreen()),
                    child: const Text(
                      'Settings',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => _open(context, const HowToPlayScreen()),
                child: const Text('How to Play'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
