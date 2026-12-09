import 'package:sqflite/sqflite.dart';

/// Reads and writes rows of the `settings` table.
///
/// Defaults live here, in code. A key with no row returns its default.
class SettingsDao {
  SettingsDao(this._db);

  final Database _db;

  /// Temporary key used by the Settings placeholder until Task 8.
  static const placeholderToggle = 'placeholder_toggle';

  /// Highlight wrong fills while playing. On by default.
  static const showMistakes = 'show_mistakes';

  static const Map<String, String> defaults = {
    placeholderToggle: 'false',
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

  Future<void> set(String key, String value) async {
    await _db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> getBool(String key) async => (await get(key)) == 'true';

  Future<void> setBool(String key, bool value) => set(key, value.toString());
}
