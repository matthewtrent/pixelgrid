import 'package:material_ui/material_ui.dart';

import '../services/settings_dao.dart';
import '../theme/app_theme.dart';

/// The user's settings, kept in memory for the UI and saved to the database.
///
/// Each setter updates memory and notifies first, then writes, so the UI
/// changes immediately. Unknown or corrupt stored values fall back to the
/// defaults in [SettingsDao.defaults].
class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._dao) {
    _apply(SettingsDao.defaults);
  }

  final SettingsDao _dao;

  late ThemeMode _themeMode;
  late AccentColor _accent;
  late int _musicVolume;
  late bool _musicEnabled;
  late bool _soundEffectsEnabled;
  late bool _showMistakes;
  bool _loaded = false;
  bool _disposed = false;

  ThemeMode get themeMode => _themeMode;
  AccentColor get accent => _accent;

  /// 0 to 100.
  int get musicVolume => _musicVolume;
  bool get musicEnabled => _musicEnabled;
  bool get soundEffectsEnabled => _soundEffectsEnabled;
  bool get showMistakes => _showMistakes;

  /// False until [load] has read the database.
  bool get isLoaded => _loaded;

  Future<void> load() async {
    final values = await _dao.getAll();
    if (_disposed) return;
    _apply(values);
    _loaded = true;
    notifyListeners();
  }

  void _apply(Map<String, String> v) {
    _themeMode = _parseThemeMode(v[SettingsDao.themeMode]);
    _accent = AccentColor.fromId(v[SettingsDao.accentColor]);
    _musicVolume = _parseVolume(v[SettingsDao.musicVolume]);
    _musicEnabled = _parseBool(v, SettingsDao.musicEnabled);
    _soundEffectsEnabled = _parseBool(v, SettingsDao.soundEffectsEnabled);
    _showMistakes = _parseBool(v, SettingsDao.showMistakes);
  }

  static ThemeMode _parseThemeMode(String? value) => switch (value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  static int _parseVolume(String? value) {
    final parsed = int.tryParse(value ?? '');
    if (parsed == null) {
      return int.parse(SettingsDao.defaults[SettingsDao.musicVolume]!);
    }
    return parsed.clamp(0, 100);
  }

  static bool _parseBool(Map<String, String> v, String key) {
    final value = v[key];
    if (value == 'true') return true;
    if (value == 'false') return false;
    return SettingsDao.defaults[key] == 'true';
  }

  // --- setters ----------------------------------------------------------------

  Future<void> setThemeMode(ThemeMode mode) {
    if (mode == _themeMode) return Future.value();
    _themeMode = mode;
    _notify();
    return _dao.set(SettingsDao.themeMode, mode.name);
  }

  Future<void> setAccent(AccentColor accent) {
    if (accent == _accent) return Future.value();
    _accent = accent;
    _notify();
    return _dao.set(SettingsDao.accentColor, accent.id);
  }

  /// Changes the volume in memory only, for live feedback while the slider is
  /// dragged. Call [setMusicVolume] when the drag ends to save it.
  void previewMusicVolume(int volume) {
    final clamped = volume.clamp(0, 100);
    if (clamped == _musicVolume) return;
    _musicVolume = clamped;
    _notify();
  }

  Future<void> setMusicVolume(int volume) {
    _musicVolume = volume.clamp(0, 100);
    _notify();
    return _dao.set(SettingsDao.musicVolume, '$_musicVolume');
  }

  Future<void> setMusicEnabled(bool value) {
    if (value == _musicEnabled) return Future.value();
    _musicEnabled = value;
    _notify();
    return _dao.setBool(SettingsDao.musicEnabled, value);
  }

  Future<void> setSoundEffectsEnabled(bool value) {
    if (value == _soundEffectsEnabled) return Future.value();
    _soundEffectsEnabled = value;
    _notify();
    return _dao.setBool(SettingsDao.soundEffectsEnabled, value);
  }

  Future<void> setShowMistakes(bool value) {
    if (value == _showMistakes) return Future.value();
    _showMistakes = value;
    _notify();
    return _dao.setBool(SettingsDao.showMistakes, value);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
