import 'package:material_ui/material_ui.dart';

import '../widgets/closable_screen.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ClosableScreen(
      title: 'Stats',
      child: Center(child: Text('Stats coming soon')),
    );
  }
}
