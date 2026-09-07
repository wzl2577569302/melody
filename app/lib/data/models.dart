import 'dart:convert';

/// 数据模型（严格对齐 `shared-contracts.md §1`）。
///
/// **字段名/类型不可改**。本机私密字段（如 `Song.path`）仅在客户端内部使用，
/// 同步后端时必须用 [Song.toSyncJson] 剥离。

// ---------------------------------------------------------------------------
// Song
// ---------------------------------------------------------------------------

class Song {
  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumArtist,
    required this.durationMs,
    required this.trackNumber,
    required this.year,
    required this.coverUri,
    required this.path,
  });

  /// 本地稳定 id（path 的 hash 或 MediaStore id）。
  final String id;
  final String title;
  final String artist;
  final String album;
  final String albumArtist;
  final int durationMs;
  final int trackNumber;
  final int year;
  final String? coverUri; // 内嵌/同名封面 uri（本地可访问）

  /// 【本机私密】文件系统路径，绝不网络传输。
  final String path;

  factory Song.fromJson(Map<String, dynamic> json) {
    return Song(
      id: json['id'] as String,
      title: json['title'] as String? ?? '',
      artist: json['artist'] as String? ?? '',
      album: json['album'] as String? ?? '',
      albumArtist: json['albumArtist'] as String? ?? '',
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      trackNumber: (json['trackNumber'] as num?)?.toInt() ?? 0,
      year: (json['year'] as num?)?.toInt() ?? 0,
      coverUri: json['coverUri'] as String?,
      path: json['path'] as String? ?? '',
    );
  }

  /// 本地序列化（含 path，仅本机使用）。
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'albumArtist': albumArtist,
        'durationMs': durationMs,
        'trackNumber': trackNumber,
        'year': year,
        'coverUri': coverUri,
        'path': path,
      };

  /// 同步到后端的序列化（**剥离 path**，shared-contracts §4 红线）。
  Map<String, dynamic> toSyncJson() {
    final m = toJson();
    m.remove('path');
    return m;
  }

  Song copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    String? albumArtist,
    int? durationMs,
    int? trackNumber,
    int? year,
    String? coverUri,
    String? path,
  }) {
    return Song(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      albumArtist: albumArtist ?? this.albumArtist,
      durationMs: durationMs ?? this.durationMs,
      trackNumber: trackNumber ?? this.trackNumber,
      year: year ?? this.year,
      coverUri: coverUri ?? this.coverUri,
      path: path ?? this.path,
    );
  }
}

// ---------------------------------------------------------------------------
// Album / Artist（由 Song 聚合派生，可不独立存储）
// ---------------------------------------------------------------------------

class Album {
  const Album({
    required this.id,
    required this.title,
    required this.artist,
    required this.year,
    required this.coverUri,
    required this.songIds,
  });

  final String id;
  final String title;
  final String artist;
  final int year;
  final String? coverUri;
  final List<String> songIds;

  factory Album.fromJson(Map<String, dynamic> json) => Album(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        artist: json['artist'] as String? ?? '',
        year: (json['year'] as num?)?.toInt() ?? 0,
        coverUri: json['coverUri'] as String?,
        songIds: (json['songIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'year': year,
        'coverUri': coverUri,
        'songIds': songIds,
      };
}

class Artist {
  const Artist({
    required this.id,
    required this.name,
    required this.albumIds,
    required this.songIds,
  });

  final String id;
  final String name;
  final List<String> albumIds;
  final List<String> songIds;

  factory Artist.fromJson(Map<String, dynamic> json) => Artist(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        albumIds: (json['albumIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        songIds: (json['songIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'albumIds': albumIds,
        'songIds': songIds,
      };
}

// ---------------------------------------------------------------------------
// Playlist（含 "喜欢" 特殊歌单 type=favorite）
// ---------------------------------------------------------------------------

class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.type,
    required this.songIds,
    required this.coverUri,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String type; // 'normal' | 'favorite'
  final List<String> songIds;
  final String? coverUri; // 取首曲封面
  final int createdAt; // 毫秒时间戳
  final int updatedAt;

  factory Playlist.fromJson(Map<String, dynamic> json) => Playlist(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        type: json['type'] as String? ?? 'normal',
        songIds: (json['songIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        coverUri: json['coverUri'] as String?,
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
        updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'songIds': songIds,
        'coverUri': coverUri,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };
}

// ---------------------------------------------------------------------------
// BehaviorLog（agent 燃料）
// ---------------------------------------------------------------------------

class BehaviorLog {
  const BehaviorLog({
    required this.id,
    required this.songId,
    required this.action,
    required this.positionMs,
    required this.ts,
    this.source,
    this.hourOfDay,
    this.isShuffle,
  });

  final String id;
  final String songId;
  final String action; // play|pause|skip|complete|fav|unfav
  final int positionMs; // 触发时的播放位置
  final int ts; // 毫秒时间戳

  final String? source; // 来自哪个模块/歌单
  final int? hourOfDay; // 0-23
  final bool? isShuffle;

  factory BehaviorLog.fromJson(Map<String, dynamic> json) {
    final ctx = json['context'];
    final m = (ctx is Map) ? Map<String, dynamic>.from(ctx) : <String, dynamic>{};
    return BehaviorLog(
      id: json['id'] as String,
      songId: json['songId'] as String? ?? '',
      action: json['action'] as String? ?? '',
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      ts: (json['ts'] as num?)?.toInt() ?? 0,
      source: m['source'] as String?,
      hourOfDay: m['hourOfDay'] is num ? (m['hourOfDay'] as num).toInt() : null,
      isShuffle: m['isShuffle'] is bool ? m['isShuffle'] as bool : null,
    );
  }

  Map<String, dynamic> toJson() {
    final hasCtx = source != null || hourOfDay != null || isShuffle != null;
    return {
      'id': id,
      'songId': songId,
      'action': action,
      'positionMs': positionMs,
      'ts': ts,
      if (hasCtx)
        'context': {
          if (source != null) 'source': source,
          if (hourOfDay != null) 'hourOfDay': hourOfDay,
          if (isShuffle != null) 'isShuffle': isShuffle,
        },
    };
  }
}

// ---------------------------------------------------------------------------
// ChatMessage（shared-contracts §2 ChatRequest.messages）
// ---------------------------------------------------------------------------

class ChatMessage {
  const ChatMessage({required this.role, required this.content});

  final String role; // 'system' | 'user' | 'assistant'
  final String content;

  Map<String, dynamic> toJson() => {'role': role, 'content': content};

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        role: json['role'] as String? ?? 'user',
        content: json['content'] as String? ?? '',
      );
}

String encodeList(List<Map<String, dynamic>> items) =>
    jsonEncode(items);
