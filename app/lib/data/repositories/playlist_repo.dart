import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../models.dart';

/// PlaylistRepo —— 歌单 / 收藏 / 行为日志持久化（client-spec §7）。
///
/// 用 `sqlite3` 包原生 SQL（drift 生态底层即 sqlite3），无需 codegen。
/// 表结构在本类内以原生 SQL 维护。
///
/// 表：
/// - `playlists` / `playlist_items`：歌单 + 歌曲顺序
/// - `favorites`：收藏（对应单例 type=favorite 歌单的快捷表）
/// - `behavior_logs`：行为日志（agent 燃料，本地缓存 + 上报后端）
class PlaylistRepo {
  PlaylistRepo._(this._db);

  final Database _db;

  /// 创建并初始化数据库；调用方应缓存单例。
  static Future<PlaylistRepo> create() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/melody_playlists.db');
    final db = sqlite3.open(file.path);
    final repo = PlaylistRepo._(db);
    repo._initSchema();
    await repo._ensureFavoritePlaylist();
    return repo;
  }

  Future<void> close() async {
    _db.dispose();
  }

  // -------------------------------------------------------------------------
  // Schema
  // -------------------------------------------------------------------------

  void _initSchema() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS playlists (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        cover_uri TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
    ''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS playlist_items (
        playlist_id TEXT NOT NULL,
        song_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        PRIMARY KEY (playlist_id, song_id)
      );
    ''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS favorites (
        song_id TEXT PRIMARY KEY,
        added_at INTEGER NOT NULL
      );
    ''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS behavior_logs (
        id TEXT PRIMARY KEY,
        song_id TEXT NOT NULL,
        action TEXT NOT NULL,
        position_ms INTEGER NOT NULL,
        ts INTEGER NOT NULL,
        source TEXT,
        hour_of_day INTEGER,
        is_shuffle INTEGER
      );
    ''');
  }

  /// 确保存在唯一一个 type='favorite' 的"喜欢"歌单（单例）。
  Future<void> _ensureFavoritePlaylist() async {
    final existing = _db.select(
      "SELECT id FROM playlists WHERE type = 'favorite' LIMIT 1",
    );
    if (existing.isEmpty) {
      final now = DateTime.now().millisecondsSinceEpoch;
      _db.execute(
        'INSERT INTO playlists(id, name, type, cover_uri, created_at, updated_at) VALUES (?, ?, ?, NULL, ?, ?)',
        [_favoritePlaylistId, '喜欢', 'favorite', now, now],
      );
    }
  }

  static const String _favoritePlaylistId = '__favorite__';

  /// 同步事务 helper：执行 fn，期间发生异常自动 ROLLBACK。
  void _txn(void Function() fn) {
    _db.execute('BEGIN');
    try {
      fn();
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // -------------------------------------------------------------------------
  // Playlist CRUD
  // -------------------------------------------------------------------------

  Future<Playlist> createPlaylist(String name) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = 'pl_${now}_${name.hashCode.abs()}';
    _db.execute(
      'INSERT INTO playlists(id, name, type, cover_uri, created_at, updated_at) VALUES (?, ?, ?, NULL, ?, ?)',
      [id, name, 'normal', now, now],
    );
    return Playlist(
      id: id,
      name: name,
      type: 'normal',
      songIds: const [],
      coverUri: null,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<Playlist?> getPlaylist(String id) async {
    final rows = _db.select(
      'SELECT * FROM playlists WHERE id = ?',
      [id],
    );
    if (rows.isEmpty) return null;
    final songIds = await _playlistSongIds(id);
    return _rowToPlaylist(rows.first, songIds);
  }

  Future<List<Playlist>> allPlaylists({bool includeFavorite = true}) async {
    final sql = includeFavorite
        ? 'SELECT * FROM playlists ORDER BY updated_at DESC'
        : "SELECT * FROM playlists WHERE type = 'normal' ORDER BY updated_at DESC";
    final rows = _db.select(sql);
    final out = <Playlist>[];
    for (final r in rows) {
      final songIds = await _playlistSongIds(r['id'] as String);
      out.add(_rowToPlaylist(r, songIds));
    }
    return out;
  }

  Future<Playlist> favoritePlaylist() async {
    final rows = _db.select(
      "SELECT * FROM playlists WHERE type = 'favorite' LIMIT 1",
    );
    if (rows.isEmpty) {
      // _ensureFavoritePlaylist 应已创建；兜底再调一次
      await _ensureFavoritePlaylist();
      return favoritePlaylist();
    }
    final songIds = await _favoriteSongIds();
    return _rowToPlaylist(rows.first, songIds);
  }

  Future<void> renamePlaylist(String id, String name) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _db.execute(
      'UPDATE playlists SET name = ?, updated_at = ? WHERE id = ?',
      [name, now, id],
    );
  }

  Future<void> deletePlaylist(String id) async {
    if (id == _favoritePlaylistId) return; // 喜欢歌单不可删
    _txn(() {
      _db.execute(
        'DELETE FROM playlist_items WHERE playlist_id = ?',
        [id],
      );
      _db.execute(
        'DELETE FROM playlists WHERE id = ?',
        [id],
      );
    });
  }

  Future<void> addToPlaylist(String playlistId, List<String> songIds) async {
    if (songIds.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _txn(() {
      // 当前最大 position
      final maxRows = _db.select(
        'SELECT COALESCE(MAX(position), -1) AS m FROM playlist_items WHERE playlist_id = ?',
        [playlistId],
      );
      var pos = (maxRows.first['m'] as num?)?.toInt() ?? -1;
      for (final sid in songIds) {
        pos += 1;
        _db.execute(
          'INSERT OR IGNORE INTO playlist_items(playlist_id, song_id, position) VALUES (?, ?, ?)',
          [playlistId, sid, pos],
        );
      }
      _db.execute(
        'UPDATE playlists SET updated_at = ? WHERE id = ?',
        [now, playlistId],
      );
    });
  }

  Future<void> removeFromPlaylist(String playlistId, String songId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _db.execute(
      'DELETE FROM playlist_items WHERE playlist_id = ? AND song_id = ?',
      [playlistId, songId],
    );
    _db.execute(
      'UPDATE playlists SET updated_at = ? WHERE id = ?',
      [now, playlistId],
    );
  }

  Future<List<String>> _playlistSongIds(String playlistId) async {
    final rows = _db.select(
      'SELECT song_id FROM playlist_items WHERE playlist_id = ? ORDER BY position ASC',
      [playlistId],
    );
    return rows.map((r) => r['song_id'] as String).toList();
  }

  Playlist _rowToPlaylist(Map<String, dynamic> row, List<String> songIds) {
    return Playlist(
      id: row['id'] as String,
      name: row['name'] as String,
      type: row['type'] as String,
      songIds: songIds,
      coverUri: row['cover_uri'] as String?,
      createdAt: (row['created_at'] as num?)?.toInt() ?? 0,
      updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
    );
  }

  // -------------------------------------------------------------------------
  // Favorites
  // -------------------------------------------------------------------------

  Future<bool> isFavorite(String songId) async {
    final rows = _db.select(
      'SELECT song_id FROM favorites WHERE song_id = ? LIMIT 1',
      [songId],
    );
    return rows.isNotEmpty;
  }

  Future<void> setFavorite(String songId, {required bool favorite}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (favorite) {
      _db.execute(
        'INSERT OR REPLACE INTO favorites(song_id, added_at) VALUES (?, ?)',
        [songId, now],
      );
    } else {
      _db.execute(
        'DELETE FROM favorites WHERE song_id = ?',
        [songId],
      );
    }
  }

  Future<Set<String>> favoriteSongIds() async {
    final rows = _db.select('SELECT song_id FROM favorites');
    return rows.map((r) => r['song_id'] as String).toSet();
  }

  Future<List<String>> _favoriteSongIds() async {
    final rows = _db.select(
      'SELECT song_id FROM favorites ORDER BY added_at DESC',
    );
    return rows.map((r) => r['song_id'] as String).toList();
  }

  // -------------------------------------------------------------------------
  // Behavior logs
  // -------------------------------------------------------------------------

  Future<void> insertBehaviorLog(BehaviorLog log) async {
    _db.execute(
      '''INSERT OR REPLACE INTO behavior_logs
         (id, song_id, action, position_ms, ts, source, hour_of_day, is_shuffle)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        log.id,
        log.songId,
        log.action,
        log.positionMs,
        log.ts,
        log.source,
        log.hourOfDay ?? -1,
        log.isShuffle == true ? 1 : 0,
      ],
    );
  }

  Future<List<BehaviorLog>> recentBehaviorLogs({int limit = 200}) async {
    final rows = _db.select(
      'SELECT * FROM behavior_logs ORDER BY ts DESC LIMIT ?',
      [limit],
    );
    return rows.map(_rowToBehaviorLog).toList();
  }

  Future<int> clearBehaviorLogs() async {
    _db.execute('DELETE FROM behavior_logs');
    return _db.updatedRows;
  }

  BehaviorLog _rowToBehaviorLog(Row r) {
    final hod = r['hour_of_day'] as int?;
    final shuf = r['is_shuffle'] as int?;
    return BehaviorLog(
      id: r['id'] as String,
      songId: r['song_id'] as String,
      action: r['action'] as String,
      positionMs: (r['position_ms'] as num?)?.toInt() ?? 0,
      ts: (r['ts'] as num?)?.toInt() ?? 0,
      source: r['source'] as String?,
      hourOfDay: hod == null || hod < 0 ? null : hod,
      isShuffle: shuf == null ? null : shuf == 1,
    );
  }

  // -------------------------------------------------------------------------
  // 写操作确认辅助（参考 Musio）—— 由 UI 层弹确认后调用本类落盘。
  // 这里只提供"原子操作"：UI 决定是否调。
  // -------------------------------------------------------------------------

  /// 接收 agent 返回的"建歌单"意图（歌名 + songIds），创建歌单并返回。
  /// **UI 必须先弹确认对话框**，用户同意后才调用本方法。
  Future<Playlist> createPlaylistFromIntent(
    String name,
    List<String> songIds,
  ) async {
    final pl = await createPlaylist(name);
    if (songIds.isNotEmpty) {
      await addToPlaylist(pl.id, songIds);
    }
    return pl;
  }
}
