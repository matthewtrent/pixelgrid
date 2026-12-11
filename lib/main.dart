import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'providers/settings_provider.dart';
import 'services/app_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await startApp();
}

/// Opens the database, loads the settings and shows the app.
///
/// If the database cannot be opened (a damaged file, or no room left on the
/// device) the app would otherwise die here and leave a blank screen, so an
/// error page with a retry button is shown instead. [StartupErrorApp] calls
/// this again when the button is tapped.
Future<void> startApp() async {
  try {
    final database = await AppDatabase.open();
    // Load settings before the first frame so the saved theme shows at once.
    final settings = SettingsProvider(database.settings);
    await settings.load();
    runApp(PixelGridApp(database: database, settings: settings));
  } catch (error, stack) {
    debugPrint('PixelGrid: could not start: $error');
    debugPrintStack(stackTrace: stack);
    runApp(StartupErrorApp(message: '$error', onRetry: startApp));
  }
}
