import 'dart:convert';

import 'puzzle.dart';

/// Thrown when a manifest is not valid. The message says what is wrong.
class ManifestFormatException implements Exception {
  ManifestFormatException(this.message);

  final String message;

  @override
  String toString() => 'ManifestFormatException: $message';
}

/// Parses and validates puzzle manifests. Bundled and remote manifests share
/// this format:
///
/// ```json
/// { "version": 1, "puzzles": [
///   { "id": "5x5-001", "name": "Heart", "creator": "Matthew",
///     "solution": ["01010", "11111", "11111", "01110", "00100"] } ] }
/// ```
class PuzzleManifest {
  const PuzzleManifest._();

  static const supportedVersion = 1;

  /// Parses manifest JSON text. Throws [ManifestFormatException] on any
  /// problem, including text that is not JSON.
  static List<Puzzle> parse(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (e) {
      throw ManifestFormatException('Not valid JSON: ${e.message}');
    }
    return fromJson(decoded);
  }

  /// Validates an already decoded manifest.
  static List<Puzzle> fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw ManifestFormatException('Manifest must be a JSON object.');
    }
    final version = json['version'];
    if (version != supportedVersion) {
      throw ManifestFormatException(
        'Unsupported manifest version: $version (expected $supportedVersion).',
      );
    }
    final list = json['puzzles'];
    if (list is! List) {
      throw ManifestFormatException('"puzzles" must be a list.');
    }

    final seen = <String>{};
    final puzzles = <Puzzle>[];
    for (var i = 0; i < list.length; i++) {
      final puzzle = _parsePuzzle(list[i], i);
      if (!seen.add(puzzle.id)) {
        throw ManifestFormatException('Duplicate puzzle id: "${puzzle.id}".');
      }
      puzzles.add(puzzle);
    }
    return puzzles;
  }

  static Puzzle _parsePuzzle(Object? entry, int index) {
    final where = 'Puzzle at index $index';
    if (entry is! Map<String, dynamic>) {
      throw ManifestFormatException('$where must be an object.');
    }
    final id = _requiredString(entry, 'id', where);
    final name = _requiredString(entry, 'name', where);
    final creatorValue = entry['creator'];
    if (creatorValue != null && creatorValue is! String) {
      throw ManifestFormatException('$where: "creator" must be a string.');
    }
    final creator = (creatorValue as String?)?.trim() ?? '';

    final rows = entry['solution'];
    if (rows is! List || rows.isEmpty || rows.any((r) => r is! String)) {
      throw ManifestFormatException(
        'Puzzle "$id": "solution" must be a non-empty list of strings.',
      );
    }
    final size = rows.length;
    final grid = <List<bool>>[];
    for (var r = 0; r < size; r++) {
      final row = rows[r] as String;
      if (row.length != size) {
        throw ManifestFormatException(
          'Puzzle "$id": row $r has ${row.length} cells, expected $size.',
        );
      }
      final cells = <bool>[];
      for (final unit in row.codeUnits) {
        if (unit == 0x30) {
          cells.add(false);
        } else if (unit == 0x31) {
          cells.add(true);
        } else {
          throw ManifestFormatException(
            'Puzzle "$id": row $r contains "${String.fromCharCode(unit)}", '
            'only 0 and 1 are allowed.',
          );
        }
      }
      grid.add(cells);
    }
    return Puzzle(id: id, name: name, creator: creator, solution: grid);
  }

  static String _requiredString(
    Map<String, dynamic> map,
    String key,
    String where,
  ) {
    final value = map[key];
    if (value is! String || value.trim().isEmpty) {
      throw ManifestFormatException(
        '$where: "$key" must be a non-empty string.',
      );
    }
    return value.trim();
  }
}
