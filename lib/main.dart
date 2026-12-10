import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'providers/settings_provider.dart';
import 'services/app_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = await AppDatabase.open();
  // Load settings before the first frame so the saved theme shows at once.
  final settings = SettingsProvider(database.settings);
  await settings.load();
  runApp(PixelGridApp(database: database, settings: settings));
}
