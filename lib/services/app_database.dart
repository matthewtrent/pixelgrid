import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'progress_dao.dart';
import 'puzzle_cache_dao.dart';
import 'settings_dao.dart';

/// Owns the SQLite connection for the whole app.
///
/// Schema (version 1):
/// - `settings`: key/value pairs. A missing row means "use the default".
/// - `puzzle_progress`: one row per puzzle the player has started.
/// - `puzzle_cache`: puzzles last fetched from the remote manifest.
class AppDatabase {
  AppDatabase._(this._db);

  static const fileName = 'pixelgrid.db';
  static const version = 1;

  final Database _db;

  /// The raw connection, for DAOs.
  Database get db => _db;

  late final SettingsDao settings = SettingsDao(_db);
  late final ProgressDao progress = ProgressDao(_db);
  late final PuzzleCacheDao puzzleCache = PuzzleCacheDao(_db);

  /// Opens (and creates, if needed) the database.
  ///
  /// [path] defaults to the app's database folder. Tests pass
  /// [inMemoryDatabasePath] together with an ffi [factory].
  static Future<AppDatabase> open({
    String? path,
    DatabaseFactory? factory,
  }) async {
    final f = factory ?? databaseFactory;
    final resolved = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      resolved,
      options: OpenDatabaseOptions(
        version: version,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return AppDatabase._(db);
  }

  Future<void> close() => _db.close();

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE puzzle_progress (
        puzzle_id TEXT PRIMARY KEY,
        size INTEGER NOT NULL,
        state TEXT NOT NULL CHECK (state IN ('in_progress', 'completed')),
        grid_json TEXT,
        elapsed_seconds INTEGER NOT NULL DEFAULT 0,
        best_seconds INTEGER,
        completed_at INTEGER,
        last_played_at INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE puzzle_cache (
        id TEXT PRIMARY KEY,
        size INTEGER NOT NULL,
        json TEXT NOT NULL,
        fetched_at INTEGER NOT NULL
      )
    ''');
  }

  /// Placeholder for future schema migrations. Add one `if (oldVersion < n)`
  /// block per version bump.
  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {}
}
