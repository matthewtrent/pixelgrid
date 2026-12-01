import 'package:material_ui/material_ui.dart';

import '../widgets/app_bottom_bar.dart';

/// Placeholder puzzle screen. Task 5 adds the playable grid.
class PuzzleScreen extends StatelessWidget {
  const PuzzleScreen({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(name, style: Theme.of(context).textTheme.titleLarge),
                  Text('0:00:00', style: Theme.of(context).textTheme.titleLarge),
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
                      child: const Center(child: Text('Grid coming soon')),
                    ),
                  ),
                ),
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(Icons.edit),
                  Text('Creator'),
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
