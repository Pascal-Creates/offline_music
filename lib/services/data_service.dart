import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';

import 'package:offline_music/models/song.dart';
import 'package:offline_music/models/playlist.dart';

class DataService {
  Future<Database>? _databaseFuture;

  Future<Database> initDatabase() {
    return _databaseFuture ??= _openDatabase();
  }

  Future<Database> _openDatabase() async {
    final directory = await getApplicationDocumentsDirectory();

    final databasePath = join(directory.path, 'songs.db');

    final database = await openDatabase(
      databasePath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE songs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            duration INTEGER NOT NULL,
            filePath TEXT NOT NULL,
            fileHash TEXT NOT NULL,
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
          UNIQUE (playlist_id, song_id)
        )
      ''');
      },
    );

    return database;
  }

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

  // SONGS

  Future<int> saveSong(Song song) async {
    final db = await initDatabase();

    final id = await db.insert('songs', {
      'title': song.title,
      'duration': song.duration.inMilliseconds,
      'filePath': song.filePath,
      'fileHash': song.fileHash,
      'coverPath': song.coverPath,
      'coverColor': song.coverColor,
    });

    return id;
  }

  Future<List<Song>> getSongs() async {
    final db = await initDatabase();

    final maps = await db.query('songs');

    return maps.map((map) => Song.fromMap(map)).toList();
  }

  Future<Song?> getSongById(int id) async {
    final db = await initDatabase();

    final maps = await db.query('songs', where: 'id = ?', whereArgs: [id]);

    if (maps.isEmpty) {
      return null;
    }

    return Song.fromMap(maps.first);
  }

  Future<void> deleteSong(int id) async {
    final db = await initDatabase();

    await db.transaction((txn) async {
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
      where: 'fileHash = ?',
      whereArgs: [fileHash],
      limit: 1,
    );

    return maps.isNotEmpty;
  }

  // PLAYLISTS

  Future<bool> songIsInPlaylist(int playlistId, int songId) async {
    final db = await initDatabase();

    final result = await db.query(
      'playlist_songs',
      where: 'playlist_id = ? AND song_id = ?',
      whereArgs: [playlistId, songId],
      limit: 1,
    );

    return result.isNotEmpty;
  }

  Future<int> createPlaylist(String name) async {
    final db = await initDatabase();

    final id = await db.insert('playlists', {'name': name});

    return id;
  }

  Future<List<Playlist>> getPlaylists() async {
    final db = await initDatabase();

    final maps = await db.query('playlists');

    final List<Playlist> playlists = [];

    for (final map in maps) {
      final playlist = Playlist(
        id: map['id'] as int,
        name: map['name'] as String,
      );

      playlists.add(playlist);
    }

    return playlists;
  }

  Future<void> deletePlaylist(int id) async {
    final db = await initDatabase();

    await db.transaction((txn) async {
      await txn.delete(
        'playlist_songs',
        where: 'playlist_id = ?',
        whereArgs: [id],
      );

      await txn.delete('playlists', where: 'id = ?', whereArgs: [id]);
    });
  }

  // PLAYLIST SONGS

  Future<void> addSongToPlaylist(int playlistId, int songId) async {
    final db = await initDatabase();

    await db.transaction((txn) async {
      final existing = await txn.query(
        'playlist_songs',
        where: 'playlist_id = ? AND song_id = ?',
        whereArgs: [playlistId, songId],
        limit: 1,
      );

      if (existing.isNotEmpty) return;

      final result = await txn.rawQuery(
        '''
      SELECT COALESCE(MAX(position), -1) + 1 AS next_position
      FROM playlist_songs
      WHERE playlist_id = ?
      ''',
        [playlistId],
      );

      final nextPosition = result.first['next_position'] as int;

      await txn.insert('playlist_songs', {
        'playlist_id': playlistId,
        'song_id': songId,
        'position': nextPosition,
      });
    });
  }

  Future<void> removeSongFromPlaylist(int playlistId, int songId) async {
    final db = await initDatabase();

    await db.delete(
      'playlist_songs',
      where: 'playlist_id = ? AND song_id = ?',
      whereArgs: [playlistId, songId],
    );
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
