import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../models/puzzle.dart';
import '../models/puzzle_manifest.dart';
import 'puzzle_cache_dao.dart';

/// Why a remote fetch failed, in words the UI can show.
class RemoteFetchException implements Exception {
  RemoteFetchException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() =>
      'RemoteFetchException: $message${cause == null ? '' : ' ($cause)'}';
}

/// Loads puzzles from three places:
///
/// 1. Bundled manifests in `assets/puzzles/<size>/puzzles.json` (always there).
/// 2. The `puzzle_cache` table: the last successful remote download.
/// 3. The remote manifest at [remoteUrl], over HTTPS.
///
/// A remote or cached puzzle replaces a bundled one with the same id.
class PuzzleRepository {
  PuzzleRepository({
    AssetBundle? bundle,
    this.client,
    this.cache,
    this.remoteUrl,
    this.timeout = defaultTimeout,
    DateTime Function()? clock,
  }) : _bundle = bundle ?? rootBundle,
       _clock = clock ?? DateTime.now {
    final url = remoteUrl;
    if (url != null && url.scheme != 'https') {
      throw ArgumentError.value(url, 'remoteUrl', 'must use https');
    }
    if (url != null && client == null) {
      throw ArgumentError('A remoteUrl needs an http client.');
    }
  }

  static const defaultTimeout = Duration(seconds: 10);

  /// Responses larger than this are rejected without being parsed.
  static const maxResponseBytes = 1024 * 1024;

  final AssetBundle _bundle;

  /// Used for the remote manifest. Required when [remoteUrl] is set.
  final http.Client? client;

  /// Where the last download is kept for offline use. Optional.
  final PuzzleCacheDao? cache;
  final DateTime Function() _clock;
  final Duration timeout;

  /// The remote manifest, or null when remote puzzles are turned off.
  final Uri? remoteUrl;

  bool get hasRemote => remoteUrl != null;

  /// One manifest per size folder, e.g. `assets/puzzles/5x5/puzzles.json`.
  /// Matching by pattern means a new size folder is picked up automatically.
  static final _manifestPattern = RegExp(
    r'^assets/puzzles/[^/]+/puzzles\.json$',
  );

  /// Reads every bundled manifest. Returns puzzles sorted by size, then id.
  ///
  /// Throws [ManifestFormatException] if a manifest is invalid or the same id
  /// appears in two manifests.
  Future<List<Puzzle>> loadBundled() async {
    final assets = await AssetManifest.loadFromAssetBundle(_bundle);
    final paths = assets.listAssets().where(_manifestPattern.hasMatch).toList()
      ..sort();

    final puzzles = <Puzzle>[];
    final seen = <String, String>{};
    for (final path in paths) {
      final parsed = PuzzleManifest.parse(await _bundle.loadString(path));
      for (final puzzle in parsed) {
        final other = seen[puzzle.id];
        if (other != null) {
          throw ManifestFormatException(
            'Duplicate puzzle id "${puzzle.id}" in $path and $other.',
          );
        }
        seen[puzzle.id] = path;
        puzzles.add(puzzle);
      }
    }
    return sortPuzzles(puzzles);
  }

  /// The puzzles from the last successful download. Empty if there is no
  /// cache, nothing was downloaded yet, or the cache is damaged (it is then
  /// cleared so the next download starts clean).
  Future<List<Puzzle>> loadCached() async {
    final cache = this.cache;
    if (cache == null) return const [];
    try {
      return await cache.readAll();
    } catch (e) {
      debugPrint('PuzzleRepository: ignoring damaged puzzle cache: $e');
      try {
        await cache.clear();
      } catch (_) {}
      return const [];
    }
  }

  /// Downloads and validates the remote manifest, then replaces the cache
  /// with it. Throws [RemoteFetchException] on any failure; the cache is left
  /// untouched in that case.
  Future<List<Puzzle>> fetchRemote() async {
    final url = remoteUrl;
    final client = this.client;
    if (url == null || client == null) {
      throw RemoteFetchException('Remote puzzles are turned off.');
    }

    final http.Response response;
    try {
      response = await client
          .get(url, headers: const {'Accept': 'application/json'})
          .timeout(timeout);
    } on TimeoutException catch (e) {
      throw RemoteFetchException('The puzzle server took too long.', e);
    } on SocketException catch (e) {
      throw RemoteFetchException('No internet connection.', e);
    } on http.ClientException catch (e) {
      throw RemoteFetchException('Could not reach the puzzle server.', e);
    }

    if (response.statusCode != 200) {
      throw RemoteFetchException(
        'The puzzle server returned an error (${response.statusCode}).',
      );
    }
    if (response.bodyBytes.length > maxResponseBytes) {
      throw RemoteFetchException('The puzzle file is too large.');
    }

    final List<Puzzle> puzzles;
    try {
      puzzles = PuzzleManifest.parse(utf8.decode(response.bodyBytes));
    } on FormatException catch (e) {
      // ManifestFormatException is not a FormatException, so bad UTF-8 is
      // handled here and manifest errors below.
      throw RemoteFetchException('The puzzle file is not valid.', e);
    } on ManifestFormatException catch (e) {
      throw RemoteFetchException('The puzzle file is not valid.', e);
    }

    final cache = this.cache;
    if (cache != null) {
      try {
        await cache.replaceAll(puzzles, nowMs: _clock().millisecondsSinceEpoch);
      } catch (e) {
        // The download is still good; it just will not be there offline.
        debugPrint('PuzzleRepository: could not cache remote puzzles: $e');
      }
    }
    return sortPuzzles(puzzles);
  }

  /// [base] plus [extra], where a puzzle in [extra] replaces one in [base]
  /// with the same id. Sorted by size, then id.
  static List<Puzzle> merge(List<Puzzle> base, List<Puzzle> extra) {
    final byId = {for (final p in base) p.id: p};
    for (final p in extra) {
      byId[p.id] = p;
    }
    return sortPuzzles(byId.values.toList());
  }

  static List<Puzzle> sortPuzzles(List<Puzzle> puzzles) {
    return [...puzzles]..sort((a, b) {
      final bySize = a.size.compareTo(b.size);
      return bySize != 0 ? bySize : a.id.compareTo(b.id);
    });
  }
}
