import 'package:material_ui/material_ui.dart';

/// Full-screen page with a title and an X in the corner that returns to the
/// previous screen. Used by Stats, Settings and How to Play.
class ClosableScreen extends StatelessWidget {
  const ClosableScreen({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: SafeArea(child: child),
    );
  }
}
