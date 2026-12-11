import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/puzzle.dart';
import '../providers/progress_provider.dart';
import '../providers/puzzle_library_provider.dart';
import '../widgets/app_bottom_bar.dart';
import 'puzzle_screen.dart';

class PuzzleSelectScreen extends StatefulWidget {
  const PuzzleSelectScreen({super.key});

  @override
  State<PuzzleSelectScreen> createState() => _PuzzleSelectScreenState();
}

class _PuzzleSelectScreenState extends State<PuzzleSelectScreen> {
  /// The error the user dismissed, so the banner stays hidden until a
  /// different error (or the same one after a new attempt) comes in.
  String? _dismissedError;
  bool _wasRefreshing = false;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<PuzzleLibraryProvider>();
    // A new download attempt makes its result worth showing again.
    if (library.isRefreshing && !_wasRefreshing) _dismissedError = null;
    _wasRefreshing = library.isRefreshing;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Puzzle Select'),
        bottom: library.isRefreshing && !library.isLoading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(key: Key('remote-refreshing')),
              )
            : null,
      ),
      body: _body(context, library),
      bottomNavigationBar: const AppBottomBar(),
    );
  }

  Widget _body(BuildContext context, PuzzleLibraryProvider library) {
    if (library.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (library.error != null) {
      return const Center(child: Text('Could not load puzzles.'));
    }
    final groups = library.bySize;
    if (groups.isEmpty) {
      return const Center(child: Text('No puzzles available.'));
    }
    final error = library.remoteError;
    final showError = error != null && error != _dismissedError;
    final list = ListView(
      // Always scrollable, so pull-to-refresh works on a short list.
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (showError)
          _RemoteErrorBanner(
            message: error,
            onRetry: library.isRefreshing ? null : library.refresh,
            onDismiss: () => setState(() => _dismissedError = error),
          ),
        for (final entry in groups.entries) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  entry.value.first.sizeLabel,
                  style: Theme.of(context).textTheme.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  entry.value.first.difficulty,
                  style: Theme.of(context).textTheme.bodyMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final puzzle in entry.value) _PuzzleTile(puzzle: puzzle),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ],
    );
    if (!library.hasRemote) return list;
    return RefreshIndicator(onRefresh: library.refresh, child: list);
  }
}

/// Shown above the list when downloading new puzzles failed. The puzzles
/// already on the phone stay usable.
class _RemoteErrorBanner extends StatelessWidget {
  const _RemoteErrorBanner({
    required this.message,
    required this.onRetry,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: const Key('remote-error'),
      color: scheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Icon(Icons.cloud_off, color: scheme.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                "Couldn't get new puzzles. $message",
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
            IconButton(
              tooltip: 'Dismiss',
              onPressed: onDismiss,
              icon: Icon(Icons.close, color: scheme.onErrorContainer),
            ),
          ],
        ),
      ),
    );
  }
}

class _PuzzleTile extends StatelessWidget {
  const _PuzzleTile({required this.puzzle});

  final Puzzle puzzle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final progress = context.watch<ProgressProvider>();
    final completed = progress.isCompleted(puzzle.id);
    final inProgress = progress.isInProgress(puzzle.id);
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PuzzleScreen(puzzle: puzzle, openedFromList: true),
        ),
      ),
      child: SizedBox(
        width: 88,
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outline),
              ),
              child: completed
                  ? Icon(
                      Icons.check_circle,
                      key: Key('completed-${puzzle.id}'),
                      color: scheme.primary,
                    )
                  : inProgress
                  ? Icon(
                      Icons.timelapse,
                      key: Key('in-progress-${puzzle.id}'),
                      color: scheme.tertiary,
                    )
                  : Icon(Icons.grid_on, color: scheme.outline),
            ),
            const SizedBox(height: 4),
            Text(
              puzzle.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
