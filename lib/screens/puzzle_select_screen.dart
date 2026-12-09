import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/puzzle.dart';
import '../providers/puzzle_library_provider.dart';
import '../widgets/app_bottom_bar.dart';
import 'puzzle_screen.dart';

class PuzzleSelectScreen extends StatelessWidget {
  const PuzzleSelectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<PuzzleLibraryProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Puzzle Select')),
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final entry in groups.entries) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                entry.value.first.sizeLabel,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(width: 8),
              Text(
                entry.value.first.difficulty,
                style: Theme.of(context).textTheme.bodyMedium,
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
  }
}

class _PuzzleTile extends StatelessWidget {
  const _PuzzleTile({required this.puzzle});

  final Puzzle puzzle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => PuzzleScreen(puzzle: puzzle)),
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
              child: Icon(Icons.grid_on, color: scheme.outline),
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
