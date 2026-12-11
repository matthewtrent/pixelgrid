import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'config.dart';
import 'providers/progress_provider.dart';
import 'providers/puzzle_library_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/home_screen.dart';
import 'services/app_database.dart';
import 'services/audio_backend.dart';
import 'services/audio_service.dart';
import 'services/puzzle_repository.dart';
import 'services/route_observer.dart';
import 'theme/app_theme.dart';

class PixelGridApp extends StatelessWidget {
  const PixelGridApp({
    super.key,
    required this.database,
    this.settings,
    this.repository,
    this.audioBackend,
    this.httpClient,
  });

  final AppDatabase database;

  /// Settings already loaded by `main`, so the saved theme is used from the
  /// first frame. If null, settings are created here and loaded in the
  /// background (tests use this).
  final SettingsProvider? settings;

  /// Defaults to bundled puzzles plus the remote manifest at
  /// [remotePuzzlesUrl], cached in the database. Tests can pass a fake.
  final PuzzleRepository? repository;

  /// Used for the remote manifest when [repository] is null. Defaults to a
  /// real client. Tests pass a fake so they never touch the network.
  final http.Client? httpClient;

  /// Defaults to the real `audioplayers` backend. Tests pass a fake.
  final AudioBackend? audioBackend;

  @override
  Widget build(BuildContext context) {
    final preloaded = settings;
    return MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: database),
        if (preloaded != null)
          ChangeNotifierProvider<SettingsProvider>.value(value: preloaded)
        else
          ChangeNotifierProvider<SettingsProvider>(
            create: (_) => SettingsProvider(database.settings)..load(),
          ),
        Provider<AudioService>(
          // Created at launch, not on first use, so music starts on Home.
          lazy: false,
          create: (context) => AudioService(
            audioBackend ?? AudioplayersBackend(),
            context.read<SettingsProvider>(),
          )..start(),
          dispose: (_, audio) => audio.dispose(),
        ),
        ChangeNotifierProvider<ProgressProvider>(
          create: (_) => ProgressProvider(database.progress)..load(),
        ),
        ChangeNotifierProvider<PuzzleLibraryProvider>(
          create: (_) =>
              PuzzleLibraryProvider(repository ?? _defaultRepository())..load(),
        ),
      ],
      child: const _ThemedApp(),
    );
  }
}

extension on PixelGridApp {
  PuzzleRepository _defaultRepository() {
    final enabled = remotePuzzlesUrl.isNotEmpty;
    return PuzzleRepository(
      cache: database.puzzleCache,
      remoteUrl: enabled ? Uri.parse(remotePuzzlesUrl) : null,
      client: enabled ? (httpClient ?? http.Client()) : null,
    );
  }
}

/// Shown when the app cannot start at all, for example because the database
/// could not be opened. Without this the failure would leave a blank screen.
///
/// The saved accent cannot be read in this state, so the default theme is
/// used.
class StartupErrorApp extends StatefulWidget {
  const StartupErrorApp({
    super.key,
    required this.message,
    required this.onRetry,
  });

  /// The error, shown so a problem can be reported or recognised.
  final String message;

  /// Tries to start the app again. On success it replaces this app.
  final Future<void> Function() onRetry;

  @override
  State<StartupErrorApp> createState() => _StartupErrorAppState();
}

class _StartupErrorAppState extends State<StartupErrorApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    // A successful retry calls runApp and replaces this widget; a failed one
    // puts a fresh error app in its place. Either way this state is gone, so
    // there is nothing to set afterwards.
    await widget.onRetry();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PixelGrid',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          final textTheme = Theme.of(context).textTheme;
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 48,
                        color: scheme.error,
                        semanticLabel: 'Error',
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'PixelGrid could not start',
                        style: textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'The saved puzzles and settings could not be opened. '
                        'Trying again usually fixes it.',
                        style: textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        widget.message,
                        key: const Key('startup-error-message'),
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        key: const Key('startup-retry'),
                        onPressed: _retrying ? null : _retry,
                        icon: const Icon(Icons.refresh),
                        label: Text(_retrying ? 'Trying…' : 'Try again'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ThemedApp extends StatelessWidget {
  const _ThemedApp();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    return MaterialApp(
      title: 'PixelGrid',
      theme: AppTheme.light(settings.accent),
      darkTheme: AppTheme.dark(settings.accent),
      themeMode: settings.themeMode,
      navigatorObservers: [routeObserver],
      home: const HomeScreen(),
    );
  }
}
