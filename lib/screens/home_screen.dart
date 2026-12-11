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

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final progress = context.watch<ProgressProvider>();
    final library = context.watch<PuzzleLibraryProvider>();

    // The most recently played unfinished puzzle, if it still exists.
    final resumeId = progress.resumePuzzleId;
    final resume = resumeId == null ? null : library.byId(resumeId);

    // Quick start: the first puzzle not yet solved, easiest first. An
    // unfinished one counts, and carries on where it was left.
    Puzzle? next;
    for (final puzzle in library.puzzles) {
      if (!progress.isCompleted(puzzle.id)) {
        next = puzzle;
        break;
      }
    }

    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('PixelGrid', style: textTheme.displayMedium),
                        const SizedBox(height: 4),
                        Text(
                          'Nonogram puzzles',
                          style: textTheme.titleMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 32),
                        if (!library.isLoading && library.puzzles.isNotEmpty)
                          _SummaryCard(
                            progress: progress,
                            library: library,
                            next: next,
                            onQuickStart: next == null
                                ? null
                                : () => _open(
                                    context,
                                    PuzzleScreen(puzzle: next!),
                                  ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // Play is the main action, so it gets a row to itself. Sharing
              // one row with Stats and Settings let those two take their
              // natural width and squeezed Play to nothing on a narrow
              // phone, or with large system fonts.
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => _open(context, const PuzzleSelectScreen()),
                  child: const Text('Play'),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _open(context, const StatsScreen()),
                      child: const Text('Stats'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _open(context, const SettingsScreen()),
                      child: const Text('Settings'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _open(context, const HowToPlayScreen()),
                      child: const Text('How to Play'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: resume == null
                          ? null
                          : () => _open(context, PuzzleScreen(puzzle: resume)),
                      child: const Text('Resume'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// General stats and the quick start button.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.progress,
    required this.library,
    required this.next,
    required this.onQuickStart,
  });

  final ProgressProvider progress;
  final PuzzleLibraryProvider library;
  final Puzzle? next;
  final VoidCallback? onQuickStart;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final all = library.puzzles;
    final solved = all.where((p) => progress.isCompleted(p.id)).length;
    final groups = library.bySize;
    final upNext = next;

    return Card(
      key: const Key('home-summary'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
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
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                key: const Key('quick-start'),
                onPressed: onQuickStart,
                icon: const Icon(Icons.bolt),
                label: Text(
                  upNext == null
                      ? 'All puzzles solved!'
                      : 'Quick start: ${upNext.name} (${upNext.sizeLabel})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
