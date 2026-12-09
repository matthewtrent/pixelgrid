import 'package:material_ui/material_ui.dart';

import '../models/puzzle.dart';
import '../widgets/app_bottom_bar.dart';

/// Placeholder puzzle screen. Task 5 adds the playable grid.
class PuzzleScreen extends StatelessWidget {
  const PuzzleScreen({super.key, required this.puzzle});

  final Puzzle puzzle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(puzzle.name, style: textTheme.titleLarge),
                  ),
                  Text('0:00:00', style: textTheme.titleLarge),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: scheme.outline),
                      ),
                      child: Center(
                        child: Text('${puzzle.sizeLabel} grid coming soon'),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Icon(Icons.edit),
                  Text(
                    puzzle.creator.isEmpty
                        ? 'Creator: unknown'
                        : 'Creator: ${puzzle.creator}',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const AppBottomBar(),
    );
  }
}
