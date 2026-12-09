import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/settings_dao.dart';
import '../widgets/closable_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool? _toggle;

  @override
  void initState() {
    super.initState();
    context.read<SettingsDao>().getBool(SettingsDao.placeholderToggle).then((
      value,
    ) {
      if (mounted) setState(() => _toggle = value);
    });
  }

  Future<void> _onChanged(bool value) async {
    setState(() => _toggle = value);
    await context.read<SettingsDao>().setBool(
      SettingsDao.placeholderToggle,
      value,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClosableScreen(
      title: 'Settings',
      child: ListView(
        children: [
          // Temporary: proves values persist in SQLite. Task 8 replaces this.
          SwitchListTile(
            title: const Text('Placeholder toggle (temporary)'),
            value: _toggle ?? false,
            onChanged: _toggle == null ? null : _onChanged,
          ),
        ],
      ),
    );
  }
}
