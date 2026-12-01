import 'package:material_ui/material_ui.dart';

import '../widgets/app_bottom_bar.dart';
import 'puzzle_screen.dart';

/// Placeholder puzzle list. Task 4 replaces the sample tiles with real puzzles.
class PuzzleSelectScreen extends StatelessWidget {
  const PuzzleSelectScreen({super.key});

  static const _groups = ['5x5', '10x10', '15x15'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Puzzle Select')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final group in _groups) ...[
            Text(group, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Row(
              children: [
                InkWell(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PuzzleScreen(name: 'Sample $group'),
                    ),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outline,
                          ),
                        ),
                      ),
                      Text('Sample $group'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ],
      ),
      bottomNavigationBar: const AppBottomBar(),
    );
  }
}
