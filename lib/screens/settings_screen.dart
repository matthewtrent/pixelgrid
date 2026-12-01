import 'package:material_ui/material_ui.dart';

import '../widgets/closable_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ClosableScreen(
      title: 'Settings',
      child: Center(child: Text('Settings coming soon')),
    );
  }
}
