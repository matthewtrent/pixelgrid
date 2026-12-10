import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/game_sound.dart';
import '../providers/settings_provider.dart';
import 'audio_backend.dart';

enum _MusicState { stopped, playing, paused }

/// Decides when music and effects play, based on the settings and whether the
/// app is in the foreground.
///
/// - Music plays on every screen from [start] onward while music is enabled
///   and the app is in the foreground.
/// - Backgrounding the app pauses the music; returning resumes it.
/// - Effects play only when sound effects are enabled. Repeats of the same
///   effect closer than [effectGap] are dropped, so a fast drag does not
///   machine-gun the sound. The win sound is never dropped.
///
/// Backend calls run one at a time, in order. A failure (for example an audio
/// file that is not there yet) is logged once per message and otherwise
/// ignored, so sound problems never break the game.
class AudioService with WidgetsBindingObserver {
  AudioService(this._backend, this._settings, {Duration Function()? clock})
    : _clock = clock ?? _monotonic {
    _musicEnabled = _settings.musicEnabled;
    _volume = _settings.musicVolume;
    _settings.addListener(_onSettingsChanged);
  }

  static const musicFile = 'music.mp3';
  static const effectGap = Duration(milliseconds: 70);

  static final Stopwatch _stopwatch = Stopwatch()..start();
  static Duration _monotonic() => _stopwatch.elapsed;

  final AudioBackend _backend;
  final SettingsProvider _settings;
  final Duration Function() _clock;

  bool _started = false;
  bool _foreground = true;
  late bool _musicEnabled;
  late int _volume;
  _MusicState _music = _MusicState.stopped;
  final Map<GameSound, Duration> _lastPlayed = {};
  final Set<String> _logged = {};
  Future<void> _queue = Future.value();
  bool _observing = false;
  bool _disposed = false;

  /// Starts the music (if enabled) and begins following app lifecycle
  /// changes. Called once when the app starts.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    _observing = true;
    WidgetsBinding.instance.addObserver(this);
    _sync();
  }

  /// Completes when every backend call queued so far has finished.
  Future<void> get idle => _queue;

  // --- effects ----------------------------------------------------------------

  void play(GameSound sound) {
    if (_disposed || !_settings.soundEffectsEnabled) return;
    if (sound != GameSound.win) {
      final now = _clock();
      final last = _lastPlayed[sound];
      if (last != null && now - last < effectGap) return;
      _lastPlayed[sound] = now;
    }
    _run(() => _backend.playEffect(sound.fileName));
  }

  // --- reacting to changes ------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  void _onSettingsChanged() {
    final enabled = _settings.musicEnabled;
    final volume = _settings.musicVolume;
    final volumeChanged = volume != _volume;
    _musicEnabled = enabled;
    _volume = volume;
    if (volumeChanged && _music != _MusicState.stopped) {
      // Capture now: queued calls run later, after more slider moves.
      final fraction = _volumeFraction;
      _run(() => _backend.setMusicVolume(fraction));
    }
    _sync();
  }

  double get _volumeFraction => _volume / 100;

  void _sync() {
    if (_disposed) return;
    final wanted = _started && _musicEnabled;
    if (!wanted) {
      if (_music != _MusicState.stopped) {
        _music = _MusicState.stopped;
        _run(_backend.stopMusic);
      }
      return;
    }
    if (!_foreground) {
      if (_music == _MusicState.playing) {
        _music = _MusicState.paused;
        _run(_backend.pauseMusic);
      }
      return;
    }
    switch (_music) {
      case _MusicState.stopped:
        _music = _MusicState.playing;
        final volume = _volumeFraction;
        _run(() => _backend.startMusic(musicFile, volume));
      case _MusicState.paused:
        _music = _MusicState.playing;
        _run(_backend.resumeMusic);
      case _MusicState.playing:
        break;
    }
  }

  void _run(Future<void> Function() call) {
    _queue = _queue.then((_) async {
      try {
        await call();
      } catch (e) {
        final message = '$e';
        if (_logged.add(message)) {
          debugPrint('AudioService: audio call failed: $message');
        }
      }
    });
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _settings.removeListener(_onSettingsChanged);
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _run(_backend.dispose);
    await _queue;
  }
}
