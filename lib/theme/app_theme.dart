import 'package:material_ui/material_ui.dart';

/// Builds the app's light and dark themes from a single accent seed color.
///
/// Task 8 will feed the user's chosen accent color in here.
class AppTheme {
  const AppTheme._();

  static const Color defaultSeed = Colors.deepPurple;

  static ThemeData light([Color seed = defaultSeed]) =>
      _build(seed, Brightness.light);

  static ThemeData dark([Color seed = defaultSeed]) =>
      _build(seed, Brightness.dark);

  static ThemeData _build(Color seed, Brightness brightness) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
      ),
    );
  }
}
