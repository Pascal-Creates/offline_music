import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';

import 'package:offline_music/models/song.dart';
import 'package:offline_music/models/playlist.dart';

class DataService {
  Future<Database>? _databaseFuture;

  // ------------------------------------------------------------
  // DATABASE INITIALIZATION
  // ------------------------------------------------------------

  Future<Database> initDatabase() {
    final existingFuture = _databaseFuture;

    if (existingFuture != null) {
      return existingFuture;
    }

    late final Future<Database> future;

    future = _openDatabase().catchError((Object error, StackTrace stackTrace) {
      if (identical(_databaseFuture, future)) {
        _databaseFuture = null;
      }

      Error.throwWithStackTrace(error, stackTrace);
    });

    _databaseFuture = future;

    return future;
  }

  Future<Database> _openDatabase() async {
    final directory = await getApplicationDocumentsDirectory();

    final databasePath = join(directory.path, 'songs.db');

    return openDatabase(
      databasePath,

      // Database version intentionally remains 1.
      version: 1,

      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },

      onCreate: (db, version) async {
        await _createTables(db);
      },

      // Also executed for existing version-1 databases.
      onOpen: (db) async {
        await _ensureSchemaV1(db);
      },
    );
  }

  Future<void> _createTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE songs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        duration INTEGER NOT NULL,
        filePath TEXT NOT NULL,
        fileHash TEXT NOT NULL UNIQUE,
        coverPath TEXT,
        coverColor INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE playlists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE playlist_songs (
        playlist_id INTEGER NOT NULL,
        song_id INTEGER NOT NULL,
        position INTEGER NOT NULL DEFAULT 0,

        FOREIGN KEY (playlist_id)
          REFERENCES playlists(id)
          ON DELETE CASCADE,

        FOREIGN KEY (song_id)
          REFERENCES songs(id)
          ON DELETE CASCADE,

        UNIQUE (playlist_id, song_id)
      )
    ''');
  }

  // ------------------------------------------------------------
  // EXISTING VERSION 1 SCHEMA IMPROVEMENTS
  // ------------------------------------------------------------

  Future<void> _ensureSchemaV1(Database db) async {
    await db.transaction((txn) async {
      // Index for faster hash lookups.
      await txn.execute('''
        CREATE INDEX IF NOT EXISTS idx_songs_file_hash
        ON songs(fileHash)
      ''');

      // Faster playlist loading and sorting.
      await txn.execute('''
        CREATE INDEX IF NOT EXISTS idx_playlist_songs_position
        ON playlist_songs(playlist_id, position)
      ''');

      // Faster reverse lookups.
      await txn.execute('''
        CREATE INDEX IF NOT EXISTS idx_playlist_songs_song
        ON playlist_songs(song_id)
      ''');

      // Prevent duplicate song hashes in existing databases.
      await txn.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_unique_song_hash_insert
        BEFORE INSERT ON songs
        WHEN EXISTS (
          SELECT 1
          FROM songs
          WHERE fileHash = NEW.fileHash
        )
        BEGIN
          SELECT RAISE(ABORT, 'Duplicate fileHash');
        END
      ''');

      await txn.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_unique_song_hash_update
        BEFORE UPDATE OF fileHash ON songs
        WHEN EXISTS (
          SELECT 1
          FROM songs
          WHERE fileHash = NEW.fileHash
          AND id != NEW.id
        )
        BEGIN
          SELECT RAISE(ABORT, 'Duplicate fileHash');
        END
      ''');

      // Validate playlist references on existing databases.
      await txn.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_playlist_song_insert
        BEFORE INSERT ON playlist_songs
        WHEN
          NOT EXISTS (
            SELECT 1 FROM playlists
            WHERE id = NEW.playlist_id
          )
          OR
          NOT EXISTS (
            SELECT 1 FROM songs
            WHERE id = NEW.song_id
          )
        BEGIN
          SELECT RAISE(ABORT, 'Invalid playlist or song reference');
        END
      ''');

      await txn.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_playlist_song_update
        BEFORE UPDATE OF playlist_id, song_id ON playlist_songs
        WHEN
          NOT EXISTS (
            SELECT 1 FROM playlists
            WHERE id = NEW.playlist_id
          )
          OR
          NOT EXISTS (
            SELECT 1 FROM songs
            WHERE id = NEW.song_id
          )
        BEGIN
          SELECT RAISE(ABORT, 'Invalid playlist or song reference');
        END
      ''');

      // Cascade deletion for existing databases without foreign keys.
      await txn.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_delete_song_relations
        AFTER DELETE ON songs
        BEGIN
          DELETE FROM playlist_songs
          WHERE song_id = OLD.id;
        END
      ''');

      await txn.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_delete_playlist_relations
        AFTER DELETE ON playlists
        BEGIN
          DELETE FROM playlist_songs
          WHERE playlist_id = OLD.id;
        END
      ''');
    });
  }

  // ------------------------------------------------------------
  // DATABASE RESET
  // ------------------------------------------------------------

  /// Deletes the complete database.
  ///
  /// WARNING: All songs and playlists stored in the database
  /// will be permanently deleted.
  ///
  /// Only use for intentional resets or testing.
  @Deprecated('Deletes all database data. Use only for testing.')
  Future<void> recreateDatabase() async {
    final database = await _databaseFuture;

    if (database != null && database.isOpen) {
      await database.close();
    }

    _databaseFuture = null;

    final directory = await getApplicationDocumentsDirectory();

    final databasePath = join(directory.path, 'songs.db');

    await deleteDatabase(databasePath);

    await initDatabase();
  }

  // ------------------------------------------------------------
  // SONGS
  // ------------------------------------------------------------

  Future<int> saveSong(Song song) async {
    final db = await initDatabase();

    return db.transaction((txn) async {
      // Check whether the song already exists.
      final existing = await txn.query(
        'songs',
        columns: ['id'],
        where: 'fileHash = ?',
        whereArgs: [song.fileHash],
        orderBy: 'id ASC',
        limit: 1,
      );

      if (existing.isNotEmpty) {
        return existing.first['id'] as int;
      }

      // Unique constraint / trigger provides additional protection.
      final id = await txn.insert('songs', {
        'title': song.title,
        'duration': song.duration.inMilliseconds,
        'filePath': song.filePath,
        'fileHash': song.fileHash,
        'coverPath': song.coverPath,
        'coverColor': song.coverColor,
      });

      return id;
    });
  }

  Future<List<Song>> getSongs() async {
    final db = await initDatabase();

    final maps = await db.query('songs', orderBy: 'id ASC');

    return maps.map((map) => Song.fromMap(map)).toList();
  }

  Future<Song?> getSongById(int id) async {
    final db = await initDatabase();

    final maps = await db.query(
      'songs',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (maps.isEmpty) {
      return null;
    }

    return Song.fromMap(maps.first);
  }

  Future<void> deleteSong(int id) async {
    final db = await initDatabase();

    await db.transaction((txn) async {
      // Explicit deletion also supports older database schemas.
      await txn.delete('playlist_songs', where: 'song_id = ?', whereArgs: [id]);

      await txn.delete('songs', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> deleteAllSongs() async {
    final db = await initDatabase();

    await db.transaction((txn) async {
      await txn.delete('playlist_songs');
      await txn.delete('songs');
    });
  }

  Future<bool> songExists(String fileHash) async {
    final db = await initDatabase();

    final maps = await db.query(
      'songs',
      columns: ['id'],
      where: 'fileHash = ?',
      whereArgs: [fileHash],
      limit: 1,
    );

    return maps.isNotEmpty;
  }

  // ------------------------------------------------------------
  // PLAYLISTS
  // ------------------------------------------------------------

  Future<int> createPlaylist(String name) async {
    final db = await initDatabase();

    final normalizedName = name.trim();

    if (normalizedName.isEmpty) {
      throw ArgumentError('Playlist name cannot be empty.');
    }

    return db.insert('playlists', {'name': normalizedName});
  }

  Future<List<Playlist>> getPlaylists() async {
    final db = await initDatabase();

    final maps = await db.query('playlists', orderBy: 'id ASC');

    return maps.map((map) {
      return Playlist(id: map['id'] as int, name: map['name'] as String);
    }).toList();
  }

  Future<void> deletePlaylist(int id) async {
    final db = await initDatabase();

    await db.transaction((txn) async {
      // Explicit cleanup for compatibility with existing databases.
      await txn.delete(
        'playlist_songs',
        where: 'playlist_id = ?',
        whereArgs: [id],
      );

      await txn.delete('playlists', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ------------------------------------------------------------
  // PLAYLIST SONGS
  // ------------------------------------------------------------

  Future<bool> songIsInPlaylist(int playlistId, int songId) async {
    final db = await initDatabase();

    final result = await db.query(
      'playlist_songs',
      columns: ['song_id'],
      where: 'playlist_id = ? AND song_id = ?',
      whereArgs: [playlistId, songId],
      limit: 1,
    );

    return result.isNotEmpty;
  }

  Future<void> addSongToPlaylist(int playlistId, int songId) async {
    await addSongsToPlaylist(playlistId, [songId]);
  }

  Future<void> addSongsToPlaylist(int playlistId, List<int> songIds) async {
    final db = await initDatabase();

    await db.transaction((txn) async {
      // Verify playlist.
      final playlist = await txn.query(
        'playlists',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [playlistId],
        limit: 1,
      );

      if (playlist.isEmpty) {
        throw StateError('Playlist does not exist.');
      }

      if (songIds.isEmpty) {
        return;
      }

      // Remove duplicate IDs from the input.
      final uniqueSongIds = songIds.toSet().toList();

      // Verify all songs exist.
      final placeholders = List.filled(uniqueSongIds.length, '?').join(',');

      final existingSongs = await txn.rawQuery('''
        SELECT id
        FROM songs
        WHERE id IN ($placeholders)
        ''', uniqueSongIds);

      final existingIds = existingSongs.map((row) => row['id'] as int).toSet();

      final missingIds = uniqueSongIds
          .where((id) => !existingIds.contains(id))
          .toList();

      if (missingIds.isNotEmpty) {
        throw StateError('Some songs do not exist: $missingIds');
      }

      // Determine the next playlist position.
      final result = await txn.rawQuery(
        '''
        SELECT COALESCE(MAX(position), -1) + 1 AS next_position
        FROM playlist_songs
        WHERE playlist_id = ?
        ''',
        [playlistId],
      );

      var nextPosition = result.first['next_position'] as int;

      // Insert all songs inside the same transaction.
      for (final songId in uniqueSongIds) {
        final insertedId = await txn.insert('playlist_songs', {
          'playlist_id': playlistId,
          'song_id': songId,
          'position': nextPosition,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);

        // Ignore existing relations without consuming a position.
        if (insertedId != -1) {
          nextPosition++;
        }
      }
    });
  }

  Future<void> removeSongFromPlaylist(int playlistId, int songId) async {
    final db = await initDatabase();

    await db.transaction((txn) async {
      await txn.delete(
        'playlist_songs',
        where: 'playlist_id = ? AND song_id = ?',
        whereArgs: [playlistId, songId],
      );

      // Rebuild positions to avoid unnecessary gaps.
      final remaining = await txn.query(
        'playlist_songs',
        columns: ['song_id'],
        where: 'playlist_id = ?',
        whereArgs: [playlistId],
        orderBy: 'position ASC, rowid ASC',
      );

      for (var position = 0; position < remaining.length; position++) {
        await txn.update(
          'playlist_songs',
          {'position': position},
          where: 'playlist_id = ? AND song_id = ?',
          whereArgs: [playlistId, remaining[position]['song_id']],
        );
      }
    });
  }

  Future<List<Song>> getSongsFromPlaylist(int playlistId) async {
    final db = await initDatabase();

    final maps = await db.rawQuery(
      '''
      SELECT songs.*
      FROM songs
      INNER JOIN playlist_songs
        ON songs.id = playlist_songs.song_id
      WHERE playlist_songs.playlist_id = ?
      ORDER BY playlist_songs.position ASC,
               playlist_songs.rowid ASC
      ''',
      [playlistId],
    );

    return maps.map((map) => Song.fromMap(map)).toList();
  }

  Future<void> reorderPlaylistSongs(int playlistId, List<int> songIds) async {
    final db = await initDatabase();

    await db.transaction((txn) async {
      // Get the current playlist entries.
      final currentSongs = await txn.query(
        'playlist_songs',
        columns: ['song_id'],
        where: 'playlist_id = ?',
        whereArgs: [playlistId],
      );

      final currentIds = currentSongs
          .map((row) => row['song_id'] as int)
          .toSet();

      final requestedIds = songIds.toSet();

      // Prevent invalid or incomplete reorder operations.
      if (songIds.length != requestedIds.length ||
          currentIds.length != requestedIds.length ||
          !currentIds.containsAll(requestedIds)) {
        throw ArgumentError(
          'The provided song IDs must match the playlist contents.',
        );
      }

      // Update all positions atomically.
      for (var position = 0; position < songIds.length; position++) {
        await txn.update(
          'playlist_songs',
          {'position': position},
          where: 'playlist_id = ? AND song_id = ?',
          whereArgs: [playlistId, songIds[position]],
        );
      }
    });
  }
}
