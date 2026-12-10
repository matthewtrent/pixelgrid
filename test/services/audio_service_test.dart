import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/models/cell_state.dart';
import 'package:pixelgrid/models/game_sound.dart';
import 'package:pixelgrid/models/puzzle.dart';
import 'package:pixelgrid/providers/game_provider.dart';
import 'package:pixelgrid/providers/settings_provider.dart';
import 'package:pixelgrid/services/app_database.dart';
import 'package:pixelgrid/services/audio_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fake_audio_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late AppDatabase database;
  late SettingsProvider settings;
  late FakeAudioBackend backend;
  late AudioService audio;
  var now = Duration.zero;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    settings = SettingsProvider(database.settings);
    await settings.load();
    backend = FakeAudioBackend();
    now = Duration.zero;
    audio = AudioService(backend, settings, clock: () => now);
  });

  tearDown(() async {
    await audio.dispose();
    await database.close();
  });

  Future<List<String>> music() async {
    await audio.idle;
    return backend.musicCalls;
  }

  Future<List<String>> effects() async {
    await audio.idle;
    return backend.effects;
  }

  group('music', () {
    test('nothing plays before start', () async {
      expect(await music(), isEmpty);
    });

    test('start begins looping at the saved volume', () async {
      audio.start();
      expect(await music(), ['start music.mp3 0.7']);
    });

    test('calling start twice starts the music once', () async {
      audio.start();
      audio.start();
      expect(await music(), ['start music.mp3 0.7']);
    });

    test('muted means it never starts', () async {
      await settings.setMusicEnabled(false);
      audio.start();
      expect(await music(), isEmpty);
    });

    test(
      'turning music off and on during a puzzle stops and restarts',
      () async {
        audio.start();
        await settings.setMusicEnabled(false);
        await settings.setMusicEnabled(true);
        expect(await music(), [
          'start music.mp3 0.7',
          'stop',
          'start music.mp3 0.7',
        ]);
      },
    );

    test('volume changes apply live while playing', () async {
      audio.start();
      settings.previewMusicVolume(35);
      await settings.setMusicVolume(20);
      expect(await music(), [
        'start music.mp3 0.7',
        'volume 0.35',
        'volume 0.2',
      ]);
    });

    test('volume changes while stopped are used at the next start', () async {
      await settings.setMusicVolume(40);
      expect(await music(), isEmpty);
      audio.start();
      expect(await music(), ['start music.mp3 0.4']);
    });

    test('volume 0 still plays, silently', () async {
      await settings.setMusicVolume(0);
      audio.start();
      expect(await music(), ['start music.mp3 0.0']);
    });

    test('pauses in the background and resumes in the foreground', () async {
      audio.start();
      audio.didChangeAppLifecycleState(AppLifecycleState.inactive);
      audio.didChangeAppLifecycleState(AppLifecycleState.paused);
      audio.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(await music(), ['start music.mp3 0.7', 'pause', 'resume']);
    });

    test('started in the background, it plays on return', () async {
      audio.didChangeAppLifecycleState(AppLifecycleState.paused);
      audio.start();
      expect(await music(), isEmpty);
      audio.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(await music(), ['start music.mp3 0.7']);
    });

    test('turning music off while in the background stops it', () async {
      audio.start();
      audio.didChangeAppLifecycleState(AppLifecycleState.paused);
      await settings.setMusicEnabled(false);
      audio.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(await music(), ['start music.mp3 0.7', 'pause', 'stop']);
    });
  });

  group('effects', () {
    test('play when enabled', () async {
      audio.play(GameSound.fill);
      now += const Duration(seconds: 1);
      audio.play(GameSound.mark);
      audio.play(GameSound.win);
      expect(await effects(), [
        'effect fill.ogg',
        'effect mark.ogg',
        'effect win.ogg',
      ]);
    });

    test('do not play when disabled', () async {
      await settings.setSoundEffectsEnabled(false);
      audio.play(GameSound.fill);
      audio.play(GameSound.win);
      expect(await effects(), isEmpty);
    });

    test('play when music is off', () async {
      await settings.setMusicEnabled(false);
      audio.play(GameSound.fill);
      expect(await effects(), ['effect fill.ogg']);
      expect(await music(), isEmpty);
    });

    test('rapid repeats of the same effect are dropped', () async {
      audio.play(GameSound.fill);
      now += const Duration(milliseconds: 30);
      audio.play(GameSound.fill); // dropped
      now += AudioService.effectGap;
      audio.play(GameSound.fill);
      expect(await effects(), ['effect fill.ogg', 'effect fill.ogg']);
    });

    test('different effects are not throttled against each other', () async {
      audio.play(GameSound.fill);
      audio.play(GameSound.mark);
      expect(await effects(), ['effect fill.ogg', 'effect mark.ogg']);
    });

    test('the win sound is never dropped', () async {
      audio.play(GameSound.win);
      audio.play(GameSound.win);
      expect(await effects(), ['effect win.ogg', 'effect win.ogg']);
    });

    test('effects do not touch the music', () async {
      audio.start();
      audio.play(GameSound.fill);
      expect(await music(), ['start music.mp3 0.7']);
    });
  });

  group('errors', () {
    test('a failing backend never throws and later calls still run', () async {
      backend.failWith = Exception('Unable to load asset: music.mp3');
      audio.start();
      audio.play(GameSound.fill);
      await audio.idle;

      backend.failWith = null;
      now += const Duration(seconds: 1);
      audio.play(GameSound.mark);
      expect(await effects(), ['effect fill.ogg', 'effect mark.ogg']);
    });
  });

  test('dispose releases the backend and stops listening', () async {
    await audio.dispose();
    expect(backend.calls.last, 'dispose');
    final count = backend.calls.length;
    await settings.setMusicVolume(10);
    audio.start();
    audio.play(GameSound.win);
    await audio.idle;
    expect(backend.calls.length, count);
  });

  group('GameProvider sounds', () {
    List<bool> line(String s) => [for (final c in s.split('')) c == '1'];
    final puzzle = Puzzle(
      id: 't',
      name: 'T',
      creator: '',
      solution: [line('110'), line('000'), line('000')],
    );

    test('fill, drag, mark, long-press and win each report a sound', () {
      final game = GameProvider(puzzle);
      final heard = <GameSound>[];
      game.onSound = heard.add;

      game.beginStroke(1, 0); // fill
      game.continueStroke(1, 2); // drag paints more
      game.endStroke();
      expect(heard, [GameSound.fill, GameSound.fill]);

      heard.clear();
      game.markMode = true;
      game.beginStroke(2, 0); // mark
      game.endStroke();
      game.markMode = false;
      game.beginStroke(2, 1); // fill then long-press to mark
      game.upgradeStrokeToMark();
      game.endStroke();
      expect(heard, [GameSound.mark, GameSound.fill, GameSound.mark]);

      // Clear row 1, then solve.
      heard.clear();
      game.beginStroke(1, 0);
      game.continueStroke(1, 2);
      game.endStroke();
      game.beginStroke(0, 0);
      game.continueStroke(0, 1);
      game.endStroke();
      expect(game.isComplete, isTrue);
      expect(heard.last, GameSound.win);
      expect(heard.where((s) => s == GameSound.win), hasLength(1));
    });

    test('a drag that changes nothing is silent', () {
      final game = GameProvider(puzzle);
      game.markMode = true;
      game.beginStroke(0, 0);
      game.endStroke();
      game.markMode = false;
      final heard = <GameSound>[];
      game.onSound = heard.add;

      game.beginStroke(1, 0);
      game.endStroke();
      heard.clear();
      // Dragging from (0,1) over the marked (0,0): marks are left alone.
      game.beginStroke(0, 1);
      expect(game.cell(0, 1), CellState.filled);
      game.continueStroke(0, 0);
      game.endStroke();
      expect(heard, [GameSound.fill]);
    });
  });
}
