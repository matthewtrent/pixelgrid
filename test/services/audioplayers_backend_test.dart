import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelgrid/services/audio_backend.dart';

/// Stands in for the native Android player and copies the behaviour that
/// caused effects to play only once.
///
/// In audioplayers_android, `WrappedPlayer.play()` does nothing while its
/// `playing` flag is set. Low-latency (SoundPool) players never report
/// completion, so after the first play the flag stays set until `stop()` or
/// `pause()` clears it.
class FakeNativePlatform extends AudioplayersPlatformInterface {
  final Map<String, StreamController<AudioEvent>> _events = {};
  final Map<String, bool> _playing = {};
  final Map<String, String?> _source = {};

  /// Times a sound actually started, per player id.
  final Map<String, int> starts = {};

  /// Every method call, as `method playerId`.
  final List<String> calls = [];

  @override
  Future<void> create(String playerId) async {
    calls.add('create $playerId');
    _events[playerId] = StreamController<AudioEvent>.broadcast();
    _playing[playerId] = false;
  }

  @override
  Stream<AudioEvent> getEventStream(String playerId) =>
      _events[playerId]!.stream;

  @override
  Future<void> setSourceUrl(
    String playerId,
    String url, {
    bool? isLocal,
    String? mimeType,
  }) async {
    calls.add('setSourceUrl $playerId');
    _source[playerId] = url;
    _events[playerId]!.add(
      const AudioEvent(eventType: AudioEventType.prepared, isPrepared: true),
    );
  }

  @override
  Future<void> resume(String playerId) async {
    calls.add('resume $playerId');
    if (_playing[playerId] != true && _source[playerId] != null) {
      _playing[playerId] = true;
      starts[playerId] = (starts[playerId] ?? 0) + 1;
    }
  }

  @override
  Future<void> stop(String playerId) async {
    calls.add('stop $playerId');
    _playing[playerId] = false;
  }

  @override
  Future<void> pause(String playerId) async {
    calls.add('pause $playerId');
    _playing[playerId] = false;
  }

  @override
  Future<void> dispose(String playerId) async {
    calls.add('dispose $playerId');
    await _events[playerId]?.close();
  }

  @override
  Future<int?> getCurrentPosition(String playerId) async => null;

  @override
  Future<int?> getDuration(String playerId) async => null;

  // Settings calls the test does not need to model.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName.toString();
    calls.add(
      '${name.substring(8, name.length - 2)} '
      '${invocation.positionalArguments.first}',
    );
    return Future<void>.value();
  }
}

class FakeGlobalPlatform extends GlobalAudioplayersPlatformInterface {
  @override
  Future<void> init() async {}

  @override
  Stream<GlobalAudioEvent> getGlobalEventStream() => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

/// Skips copying assets to a temp file, which needs path_provider.
class FakeAudioCache extends AudioCache {
  @override
  Future<String> loadPath(String fileName) async => '/fake/$fileName';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNativePlatform platform;
  late AudioplayersBackend backend;

  setUp(() {
    platform = FakeNativePlatform();
    AudioplayersPlatformInterface.instance = platform;
    GlobalAudioplayersPlatformInterface.instance = FakeGlobalPlatform();
    backend = AudioplayersBackend(cache: FakeAudioCache());
  });

  tearDown(() => backend.dispose());

  const fillId = 'pixelgrid-sfx-fill.ogg';
  const markId = 'pixelgrid-sfx-mark.ogg';

  test('an effect plays every time, not just the first time', () async {
    for (var i = 0; i < 5; i++) {
      await backend.playEffect('fill.ogg');
    }
    expect(platform.starts[fillId], 5);
  });

  test('each effect has its own player and repeats independently', () async {
    await backend.playEffect('fill.ogg');
    await backend.playEffect('mark.ogg');
    await backend.playEffect('fill.ogg');
    await backend.playEffect('mark.ogg');
    expect(platform.starts[fillId], 2);
    expect(platform.starts[markId], 2);
  });

  test('the source is set once per effect, not on every play', () async {
    for (var i = 0; i < 3; i++) {
      await backend.playEffect('fill.ogg');
    }
    expect(
      platform.calls.where((c) => c == 'setSourceUrl $fillId'),
      hasLength(1),
    );
    expect(platform.calls.where((c) => c == 'create $fillId'), hasLength(1));
  });

  test('two plays started together set the player up once', () async {
    await Future.wait([
      backend.playEffect('fill.ogg'),
      backend.playEffect('fill.ogg'),
    ]);
    expect(platform.calls.where((c) => c == 'create $fillId'), hasLength(1));
    expect(platform.starts[fillId], greaterThanOrEqualTo(1));
  });

  test('effects use low-latency mode and the no-focus audio context', () async {
    await backend.playEffect('fill.ogg');
    expect(platform.calls, contains('setPlayerMode $fillId'));
    expect(platform.calls, contains('setAudioContext $fillId'));
  });

  test('music starts, and restarting it plays it again', () async {
    const musicId = 'pixelgrid-music';
    await backend.startMusic('music.mp3', 0.5);
    await backend.stopMusic();
    await backend.startMusic('music.mp3', 0.5);
    expect(platform.starts[musicId], 2);
  });
}
