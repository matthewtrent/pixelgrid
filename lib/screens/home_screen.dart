import 'package:material_ui/material_ui.dart';

import 'how_to_play_screen.dart';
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
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Text(
                    'PixelGrid',
                    style: Theme.of(context).textTheme.displayMedium,
                  ),
                ),
              ),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: () => _open(context, const StatsScreen()),
                    child: const Text('Stats'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () =>
                          _open(context, const PuzzleSelectScreen()),
                      child: const Text('Play'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: () => _open(context, const SettingsScreen()),
                    child: const Text('Settings'),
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
                  // Disabled until progress is saved (Task 6).
                  const Expanded(
                    child: OutlinedButton(
                      onPressed: null,
                      child: Text('Resume'),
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
