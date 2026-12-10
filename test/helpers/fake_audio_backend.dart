import 'package:pixelgrid/services/audio_backend.dart';

/// Records every audio call instead of playing anything.
///
/// Calls are stored as short strings, for example `start music.mp3 0.7`,
/// `volume 0.35`, `pause`, `resume`, `stop`, `effect fill.ogg`.
class FakeAudioBackend implements AudioBackend {
  final List<String> calls = [];

  /// When set, every call throws this, to test error handling.
  Object? failWith;

  void _record(String call) {
    calls.add(call);
    final error = failWith;
    if (error != null) throw error;
  }

  List<String> get effects =>
      calls.where((c) => c.startsWith('effect ')).toList();

  List<String> get musicCalls =>
      calls.where((c) => !c.startsWith('effect ')).toList();

  @override
  Future<void> startMusic(String fileName, double volume) async =>
      _record('start $fileName $volume');

  @override
  Future<void> setMusicVolume(double volume) async => _record('volume $volume');

  @override
  Future<void> pauseMusic() async => _record('pause');

  @override
  Future<void> resumeMusic() async => _record('resume');

  @override
  Future<void> stopMusic() async => _record('stop');

  @override
  Future<void> playEffect(String fileName) async => _record('effect $fileName');

  @override
  Future<void> dispose() async => _record('dispose');
}
