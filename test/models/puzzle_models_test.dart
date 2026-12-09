import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixelgrid/models/clues.dart';
import 'package:pixelgrid/models/puzzle.dart';
import 'package:pixelgrid/models/puzzle_manifest.dart';

List<bool> line(String s) => [for (final c in s.split('')) c == '1'];

String manifest(List<Map<String, Object?>> puzzles, {Object? version = 1}) =>
    jsonEncode({'version': version, 'puzzles': puzzles});

Map<String, Object?> entry({
  String id = 'p1',
  String name = 'Test',
  Object? creator = 'Matthew',
  Object? solution = const ['01010', '11111', '11111', '01110', '00100'],
}) => {'id': id, 'name': name, 'creator': creator, 'solution': solution};

void main() {
  group('computeLineClue', () {
    test(
      'empty line is [0]',
      () => expect(computeLineClue(line('00000')), [0]),
    );
    test(
      'full line is one run',
      () => expect(computeLineClue(line('11111')), [5]),
    );
    test('split runs', () => expect(computeLineClue(line('11011')), [2, 2]));
    test(
      'single cells',
      () => expect(computeLineClue(line('10101')), [1, 1, 1]),
    );
    test('run at the end', () => expect(computeLineClue(line('00111')), [3]));
  });

  group('Puzzle clues', () {
    final heart = Puzzle(
      id: 'h',
      name: 'Heart',
      creator: 'Matthew',
      solution: [
        line('01010'),
        line('11111'),
        line('11111'),
        line('01110'),
        line('00100'),
      ],
    );

    test('row clues', () {
      expect(heart.rowClues, [
        [1, 1],
        [5],
        [5],
        [3],
        [1],
      ]);
    });

    test('column clues', () {
      expect(heart.columnClues, [
        [2],
        [4],
        [4],
        [4],
        [2],
      ]);
    });

    test('size, label and difficulty', () {
      expect(heart.size, 5);
      expect(heart.sizeLabel, '5x5');
      expect(heart.difficulty, 'Easy');
    });
  });

  group('Puzzle difficulty', () {
    Puzzle square(int n) => Puzzle(
      id: 'x',
      name: 'x',
      creator: '',
      solution: List.generate(n, (_) => List.filled(n, false)),
    );

    test('known sizes', () {
      expect(square(10).difficulty, 'Medium');
      expect(square(15).difficulty, 'Hard');
    });

    test('unknown size becomes its own tier', () {
      expect(square(20).difficulty, '20x20');
    });
  });

  group('PuzzleManifest.parse', () {
    test('valid manifest', () {
      final puzzles = PuzzleManifest.parse(
        manifest([entry(), entry(id: 'p2', name: 'Other')]),
      );
      expect(puzzles.map((p) => p.id), ['p1', 'p2']);
      expect(puzzles.first.name, 'Test');
      expect(puzzles.first.creator, 'Matthew');
      expect(puzzles.first.solution[0], line('01010'));
    });

    test('creator is optional', () {
      final e = entry()..remove('creator');
      expect(PuzzleManifest.parse(manifest([e])).single.creator, '');
    });

    test('empty puzzle list is valid', () {
      expect(PuzzleManifest.parse(manifest([])), isEmpty);
    });

    void rejects(String source, [Pattern? message]) {
      expect(
        () => PuzzleManifest.parse(source),
        throwsA(
          isA<ManifestFormatException>().having(
            (e) => e.message,
            'message',
            message == null ? anything : contains(message),
          ),
        ),
      );
    }

    test('not JSON', () => rejects('nope', 'Not valid JSON'));
    test('top level is not an object', () => rejects('[]', 'JSON object'));
    test('wrong version', () => rejects(manifest([], version: 2), 'version'));
    test('missing version', () => rejects('{"puzzles": []}', 'version'));
    test(
      'puzzles is not a list',
      () => rejects('{"version":1,"puzzles":{}}', 'list'),
    );
    test(
      'puzzle is not an object',
      () => rejects('{"version":1,"puzzles":[1]}', 'object'),
    );
    test(
      'missing id',
      () => rejects(manifest([entry()..remove('id')]), '"id"'),
    );
    test('blank name', () => rejects(manifest([entry(name: '  ')]), '"name"'));
    test(
      'creator wrong type',
      () => rejects(manifest([entry(creator: 5)]), 'creator'),
    );
    test(
      'missing solution',
      () => rejects(manifest([entry(solution: null)]), 'solution'),
    );
    test(
      'empty solution',
      () => rejects(manifest([entry(solution: [])]), 'solution'),
    );
    test('solution row not a string', () {
      rejects(
        manifest([
          entry(solution: [1, 2]),
        ]),
        'solution',
      );
    });
    test('row too short', () {
      rejects(
        manifest([
          entry(solution: ['01010', '1111', '11111', '01110', '00100']),
        ]),
        'row 1 has 4 cells',
      );
    });
    test('row too long', () {
      rejects(
        manifest([
          entry(solution: ['010100', '11111', '11111', '01110', '00100']),
        ]),
        'row 0 has 6 cells',
      );
    });
    test('grid is not square', () {
      rejects(
        manifest([
          entry(solution: ['010', '111']),
        ]),
        'expected 2',
      );
    });
    test('character other than 0 and 1', () {
      rejects(
        manifest([
          entry(solution: ['01x10', '11111', '11111', '01110', '00100']),
        ]),
        'only 0 and 1',
      );
    });
    test('duplicate id', () {
      rejects(manifest([entry(), entry()]), 'Duplicate puzzle id: "p1"');
    });
  });

  group('bundled manifests', () {
    for (final size in ['5x5', '10x10', '15x15']) {
      test('$size manifest parses and matches its folder size', () {
        final source = File('assets/puzzles/$size/puzzles.json')
            .readAsStringSync();
        final puzzles = PuzzleManifest.parse(source);
        expect(puzzles, isNotEmpty);
        for (final p in puzzles) {
          expect(p.sizeLabel, size, reason: p.id);
        }
      });
    }
  });

  test('sample 5x5 clues (demo)', () {
    final sun = PuzzleManifest.parse(
      File('assets/puzzles/5x5/puzzles.json').readAsStringSync(),
    ).firstWhere((p) => p.name == 'Sun');
    // ignore: avoid_print
    print('Sun rows: ${sun.rowClues}\nSun columns: ${sun.columnClues}');
    expect(sun.rowClues, [
      [1, 1, 1],
      [3],
      [2, 2],
      [3],
      [1, 1, 1],
    ]);
  });
}
