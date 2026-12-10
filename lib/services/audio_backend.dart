import 'package:audioplayers/audioplayers.dart';

/// The low-level audio calls [AudioService] needs. Tests swap in a fake.
///
/// File names are relative to `assets/audio/`.
abstract class AudioBackend {
  /// Starts [fileName] looping from the beginning at [volume] (0 to 1).
  Future<void> startMusic(String fileName, double volume);

  Future<void> setMusicVolume(double volume);
  Future<void> pauseMusic();
  Future<void> resumeMusic();
  Future<void> stopMusic();

  /// Plays a short effect once, mixed over the music.
  Future<void> playEffect(String fileName);

  Future<void> dispose();
}

/// [AudioBackend] on top of the `audioplayers` package.
///
/// Audio focus on Android: the music player requests normal media focus, so
/// another app's music pauses while ours plays. Effects request no focus.
/// With the package default (focus for every player), each effect would take
/// focus from our own music player and Android would pause the music.
///
/// Replaying an effect: in low-latency mode Android's SoundPool never reports
/// that a clip finished, so the native player keeps its "playing" flag set
/// after the first play and ignores every later play request (see
/// `WrappedPlayer.play()` in audioplayers_android 5.x). Each effect is
/// therefore stopped before it is resumed, which clears that flag and starts
/// a fresh stream. The source is set once per effect, not on every play.
class AudioplayersBackend implements AudioBackend {
  AudioplayersBackend({this.cache});

  static const _folder = 'audio/';

  /// Replaces the global asset cache, for tests.
  final AudioCache? cache;

  static final _musicContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.gain,
    ),
  );

  static final _effectContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  AudioPlayer? _music;
  final Map<String, AudioPlayer> _effects = {};

  Future<AudioPlayer> _musicPlayer() async {
    final existing = _music;
    if (existing != null) return existing;
    final player = AudioPlayer(playerId: 'pixelgrid-music');
    _music = player;
    final custom = cache;
    if (custom != null) player.audioCache = custom;
    await player.setAudioContext(_musicContext);
    await player.setReleaseMode(ReleaseMode.loop);
    return player;
  }

  /// One player per effect, created and loaded on first use. Concurrent
  /// first calls share the same setup.
  final Map<String, Future<AudioPlayer>> _effectSetup = {};

  Future<AudioPlayer> _effectPlayer(String fileName) =>
      _effectSetup.putIfAbsent(fileName, () async {
        final player = AudioPlayer(playerId: 'pixelgrid-sfx-$fileName');
        _effects[fileName] = player;
        final custom = cache;
        if (custom != null) player.audioCache = custom;
        // Low-latency mode suits short clips that are played often.
        await player.setPlayerMode(PlayerMode.lowLatency);
        await player.setAudioContext(_effectContext);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(AssetSource('$_folder$fileName'));
        return player;
      });

  @override
  Future<void> startMusic(String fileName, double volume) async {
    final player = await _musicPlayer();
    await player.stop();
    await player.setVolume(volume);
    await player.play(AssetSource('$_folder$fileName'));
  }

  @override
  Future<void> setMusicVolume(double volume) async => _music?.setVolume(volume);

  @override
  Future<void> pauseMusic() async => _music?.pause();

  @override
  Future<void> resumeMusic() async => _music?.resume();

  @override
  Future<void> stopMusic() async => _music?.stop();

  @override
  Future<void> playEffect(String fileName) async {
    final Future<AudioPlayer> setup = _effectPlayer(fileName);
    final AudioPlayer player;
    try {
      player = await setup;
    } catch (_) {
      // Allow a later play to retry, for example after a failed load.
      _effectSetup.remove(fileName);
      rethrow;
    }
    // Stop first: see the class comment.
    await player.stop();
    await player.resume();
  }

  @override
  Future<void> dispose() async {
    await _music?.dispose();
    for (final player in _effects.values) {
      await player.dispose();
    }
    _music = null;
    _effects.clear();
    _effectSetup.clear();
  }
}
