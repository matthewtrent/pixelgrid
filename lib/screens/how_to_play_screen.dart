import 'package:material_ui/material_ui.dart';

import '../widgets/closable_screen.dart';

class HowToPlayScreen extends StatelessWidget {
  const HowToPlayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ClosableScreen(
      title: 'How to Play',
      child: Center(child: Text('How to play coming soon')),
    );
  }
}
