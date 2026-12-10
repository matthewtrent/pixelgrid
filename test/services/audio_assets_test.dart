import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixelgrid/models/game_sound.dart';
import 'package:pixelgrid/services/audio_service.dart';

void main() {
  test('every audio file the app plays exists and is listed in CREDITS.md', () {
    final credits = File('assets/audio/CREDITS.md').readAsStringSync();
    final files = [
      AudioService.musicFile,
      for (final sound in GameSound.values) sound.fileName,
    ];
    for (final name in files) {
      final file = File('assets/audio/$name');
      expect(file.existsSync(), isTrue, reason: '$name is missing');
      expect(file.lengthSync(), greaterThan(1000), reason: '$name is empty');
      expect(credits, contains('`$name`'), reason: '$name has no credit');
    }
  });
}
