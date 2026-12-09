import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'providers/progress_provider.dart';
import 'providers/puzzle_library_provider.dart';
import 'screens/home_screen.dart';
import 'services/app_database.dart';
import 'services/puzzle_repository.dart';
import 'services/route_observer.dart';
import 'services/settings_dao.dart';
import 'theme/app_theme.dart';

class PixelGridApp extends StatelessWidget {
  const PixelGridApp({super.key, required this.database, this.repository});

  final AppDatabase database;

  /// Defaults to the bundled-assets repository. Tests can pass a fake.
  final PuzzleRepository? repository;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: database),
        Provider<SettingsDao>.value(value: database.settings),
        ChangeNotifierProvider<ProgressProvider>(
          create: (_) => ProgressProvider(database.progress)..load(),
        ),
        ChangeNotifierProvider<PuzzleLibraryProvider>(
          create: (_) =>
              PuzzleLibraryProvider(repository ?? PuzzleRepository())..load(),
        ),
      ],
      child: MaterialApp(
        title: 'PixelGrid',
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        navigatorObservers: [routeObserver],
        home: const HomeScreen(),
      ),
    );
  }
}
