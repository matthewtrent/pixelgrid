import 'package:sqflite/sqflite.dart';

/// Reads and writes rows of the `settings` table.
///
/// Defaults live here, in code. A key with no row returns its default.
class SettingsDao {
  SettingsDao(this._db);

  final Database _db;

  /// `system`, `light` or `dark`.
  static const themeMode = 'theme_mode';

  /// Id of an accent color in `AccentColor`.
  static const accentColor = 'accent_color';

  /// Background music volume, 0 to 100.
  static const musicVolume = 'music_volume';

  static const musicEnabled = 'music_enabled';
  static const soundEffectsEnabled = 'sound_effects_enabled';

  /// Highlight wrong fills while playing.
  static const showMistakes = 'show_mistakes';

  static const Map<String, String> defaults = {
    themeMode: 'system',
    accentColor: 'purple',
    musicVolume: '70',
    musicEnabled: 'true',
    soundEffectsEnabled: 'true',
    showMistakes: 'true',
  };

  /// Returns the stored value, else the default, else null for unknown keys.
  Future<String?> get(String key) async {
    final rows = await _db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return defaults[key];
    return rows.first['value'] as String;
  }

  /// Every key in [defaults], with stored values replacing defaults. One
  /// query, used at startup.
  Future<Map<String, String>> getAll() async {
    final keys = defaults.keys.toList();
    final rows = await _db.query(
      'settings',
      columns: ['key', 'value'],
      where: 'key IN (${List.filled(keys.length, '?').join(', ')})',
      whereArgs: keys,
    );
    return {
      ...defaults,
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
  }

  Future<void> set(String key, String value) async {
    await _db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> getBool(String key) async => (await get(key)) == 'true';

  Future<void> setBool(String key, bool value) => set(key, value.toString());
}
