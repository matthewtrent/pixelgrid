import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'services/app_database.dart';
import 'services/settings_dao.dart';
import 'theme/app_theme.dart';

class PixelGridApp extends StatelessWidget {
  const PixelGridApp({super.key, required this.database});

  final AppDatabase database;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: database),
        Provider<SettingsDao>.value(value: database.settings),
      ],
      child: MaterialApp(
        title: 'PixelGrid',
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        home: const HomeScreen(),
      ),
    );
  }
}
