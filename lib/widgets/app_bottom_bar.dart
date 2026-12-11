import 'package:material_ui/material_ui.dart';

import '../screens/settings_screen.dart';
import '../screens/stats_screen.dart';

/// Bottom bar shown on Puzzle Select and Puzzle: Stats, Home, Settings.
class AppBottomBar extends StatelessWidget {
  const AppBottomBar({super.key});

  @override
  Widget build(BuildContext context) {
    // The side buttons are Expanded so they share whatever width is left
    // after the Home button, instead of claiming their natural width and
    // overflowing the bar on a narrow phone.
    return BottomAppBar(
      child: Row(
        children: [
          Expanded(
            child: TextButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const StatsScreen()),
              ),
              icon: const Icon(Icons.bar_chart),
              label: const Text(
                'Stats',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Home',
            onPressed: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
            icon: const Icon(Icons.home),
          ),
          Expanded(
            child: TextButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              ),
              icon: const Icon(Icons.settings),
              label: const Text(
                'Settings',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
