import 'package:material_ui/material_ui.dart';

/// Accent colors offered in Settings. The [id] is what is stored.
enum AccentColor {
  purple('purple', 'Purple', Colors.deepPurple),
  blue('blue', 'Blue', Colors.blue),
  teal('teal', 'Teal', Colors.teal),
  green('green', 'Green', Colors.green),
  orange('orange', 'Orange', Colors.deepOrange),
  pink('pink', 'Pink', Colors.pink);

  const AccentColor(this.id, this.label, this.seed);

  final String id;
  final String label;
  final Color seed;

  /// The color with [id], or [purple] if the id is unknown.
  static AccentColor fromId(String? id) =>
      values.firstWhere((c) => c.id == id, orElse: () => purple);
}

/// Builds the app's light and dark themes from an accent seed color.
class AppTheme {
  const AppTheme._();

  static ThemeData light([AccentColor accent = AccentColor.purple]) =>
      _build(accent.seed, Brightness.light);

  static ThemeData dark([AccentColor accent = AccentColor.purple]) =>
      _build(accent.seed, Brightness.dark);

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
