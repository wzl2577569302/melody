import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';

import '../models.dart';

/// AudioSource —— 本地音频源抽象（client-spec §7）。
///
/// `LocalAudioSource` 用 `on_audio_query` 扫描本机 MediaStore；
/// 将来可加 `FolderAudioSource`（按目录扫描文件系统）等实现。
abstract class AudioSource {
  /// 扫描本机曲库，返回 [Song] 列表（含 path，本机使用）。
  Future<List<Song>> scan();
}

/// LocalAudioSource —— 基于 `on_audio_query` 的本机曲库扫描实现。
///
/// 扫描 MediaStore（全盘 Music 目录）。**path 仅本机使用**，同步后端时由
/// [Song.toSyncJson] / [AgentClient.syncLibrary] 剥离。
///
/// Android 权限（READ_MEDIA_AUDIO）需由调用方在 UI 层请求；如未授权，
/// [scan] 返回空列表并打印警告（不抛异常，避免 UI 崩溃）。
class LocalAudioSource implements AudioSource {
  LocalAudioSource({OnAudioQuery? query}) : _query = query ?? OnAudioQuery();

  final OnAudioQuery _query;

  @override
  Future<List<Song>> scan() async {
    try {
      final items = await _query.querySongs(
        sortType: SongSortType.DATE_ADDED,
        orderType: OrderType.DESC_OR_GREATER,
        uriType: UriType.EXTERNAL,
      );
      return items.map(_toSong).toList();
    } catch (e) {
      // 多数是权限未授予；UI 层应负责请求权限。
      debugPrint('LocalAudioSource.scan failed: $e');
      return const [];
    }
  }

  /// 扫描并按专辑聚合（派生 Album 列表，便于 library 模块"专辑视图"）。
  Future<List<Album>> scanAlbums() async {
    try {
      final items = await _query.queryAlbums(
        sortType: AlbumSortType.ALBUM,
        orderType: OrderType.ASC_OR_SMALLER,
        uriType: UriType.EXTERNAL,
      );
      final songs = await scan();
      final byAlbum = <String, List<String>>{};
      for (final s in songs) {
        final key = s.album.isEmpty ? '_unknown' : s.album;
        byAlbum.putIfAbsent(key, () => []).add(s.id);
      }
      return items.map((a) {
        final title = a.album;
        return Album(
          id: a.id.toString(),
          title: title,
          artist: a.artist ?? '',
          year: 0,
          coverUri: null,
          songIds: byAlbum[title] ?? const [],
        );
      }).toList();
    } catch (e) {
      debugPrint('LocalAudioSource.scanAlbums failed: $e');
      return const [];
    }
  }

  /// 扫描并按艺人聚合（派生 Artist 列表）。
  Future<List<Artist>> scanArtists() async {
    try {
      final items = await _query.queryArtists(
        sortType: ArtistSortType.ARTIST,
        orderType: OrderType.ASC_OR_SMALLER,
        uriType: UriType.EXTERNAL,
      );
      final songs = await scan();
      final byArtist = <String, List<String>>{};
      for (final s in songs) {
        final key = s.artist.isEmpty ? '_unknown' : s.artist;
        byArtist.putIfAbsent(key, () => []).add(s.id);
      }
      return items.map((a) {
        final name = a.artist;
        return Artist(
          id: a.id.toString(),
          name: name,
          albumIds: const [],
          songIds: byArtist[name] ?? const [],
        );
      }).toList();
    } catch (e) {
      debugPrint('LocalAudioSource.scanArtists failed: $e');
      return const [];
    }
  }

  Song _toSong(SongModel m) {
    // id 用 MediaStore id（本机稳定）；同步后端时此 id 仍是客户端稳定标识。
    final id = m.id.toString();
    final path = m.data;
    final artist = m.artist ?? '';
    final album = m.album ?? '';
    return Song(
      id: id,
      title: m.title,
      artist: artist,
      album: album,
      albumArtist: artist,
      durationMs: m.duration ?? 0,
      trackNumber: m.track ?? 0,
      year: 0,
      // MVP 不在本机解析封面二进制；UI 用首字母占位。
      // 后续可加 'local://artwork/$id' scheme + LocalCoverImageProvider。
      coverUri: null,
      path: path,
    );
  }
}

/// FakeAudioSource —— 桌面/无 MediaStore 环境（web、桌面调试）用的假数据源。
/// 仅用于在无 Android 设备时让 UI 跑通；不进生产路径。
class FakeAudioSource implements AudioSource {
  FakeAudioSource();
  @override
  Future<List<Song>> scan() async {
    return [
      const Song(
        id: 'fake-1',
        title: 'Nightfall Drive',
        artist: 'Anouk Vera',
        album: 'Glass Hours',
        albumArtist: 'Anouk Vera',
        durationMs: 214000,
        trackNumber: 1,
        year: 2024,
        coverUri: null,
        path: '/fake/glass_hours/01_nightfall_drive.mp3',
      ),
      const Song(
        id: 'fake-2',
        title: 'Paper Lanterns',
        artist: 'Kai Lumen',
        album: 'Slow Bloom',
        albumArtist: 'Kai Lumen',
        durationMs: 178000,
        trackNumber: 2,
        year: 2023,
        coverUri: null,
        path: '/fake/slow_bloom/02_paper_lanterns.mp3',
      ),
      const Song(
        id: 'fake-3',
        title: 'After the Rain',
        artist: 'Mira Holt',
        album: 'Glass Hours',
        albumArtist: 'Mira Holt',
        durationMs: 245000,
        trackNumber: 4,
        year: 2024,
        coverUri: null,
        path: '/fake/glass_hours/04_after_the_rain.mp3',
      ),
    ];
  }
}
