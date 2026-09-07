import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/agent_client.dart';
import '../data/models.dart';
import '../data/repositories/playlist_repo.dart';
import '../data/sources/audio_source.dart';
import '../player/audio_player_service.dart';
import '../theme/background_presets.dart';
import '../theme/liquid_glass.dart';
import '../theme/theme_loader.dart';
import '../theme/tokens.dart';
import 'event_bus.dart';

// ---------------------------------------------------------------------------
// 基础设施服务 providers
// ---------------------------------------------------------------------------

/// 全局事件总线。main.dart 用 override 注入实例。
final eventBusProvider = Provider<EventBus>((ref) {
  throw UnimplementedError('eventBusProvider must be overridden in main()');
});

/// 本地音频源。根据平台选择 LocalAudioSource（Android）或 FakeAudioSource（其它）。
final audioSourceProvider = Provider<AudioSource>((ref) {
  if (Platform.isAndroid) return LocalAudioSource();
  return FakeAudioSource();
});

/// PlaylistRepo（drift）。main.dart override。
final playlistRepoProvider = Provider<PlaylistRepo>((ref) {
  throw UnimplementedError('playlistRepoProvider must be overridden in main()');
});

/// AudioPlayerService。main.dart override。
final audioPlayerServiceProvider = Provider<AudioPlayerService>((ref) {
  throw UnimplementedError('audioPlayerServiceProvider must be overridden in main()');
});

/// Agent 配置存储。main.dart override。
final agentConfigStoreProvider = ChangeNotifierProvider<AgentConfigStore>((ref) {
  throw UnimplementedError('agentConfigStoreProvider must be overridden in main()');
});

/// AgentClient（依赖 [agentConfigStoreProvider]）。
final agentClientProvider = Provider<AgentClient>((ref) {
  final store = ref.watch(agentConfigStoreProvider);
  return AgentClient(store);
});

// ---------------------------------------------------------------------------
// 曲库缓存 provider（library 模块用）
// ---------------------------------------------------------------------------

/// 已扫描的本机曲库（List<Song>）。首次 watch 触发扫描。
final songLibraryProvider = FutureProvider<List<Song>>((ref) async {
  final src = ref.watch(audioSourceProvider);
  return src.scan();
});

/// 所有歌单（含"喜欢"）。新建/编辑后调 `ref.invalidate(playlistsProvider)` 刷新。
/// 放在 core 以便多个模块（playlist / ai_butler）共享，避免模块间互相 import。
final playlistsProvider = FutureProvider<List<Playlist>>((ref) async {
  final repo = ref.watch(playlistRepoProvider);
  return repo.allPlaylists();
});

/// 已扫描的专辑聚合。
final albumLibraryProvider = FutureProvider<List<Album>>((ref) async {
  final src = ref.watch(audioSourceProvider);
  if (src is LocalAudioSource) return src.scanAlbums();
  // FakeAudioSource：从 songs 聚合
  final songs = await ref.watch(songLibraryProvider.future);
  return _albumsFromSongs(songs);
});

/// 已扫描的艺人聚合。
final artistLibraryProvider = FutureProvider<List<Artist>>((ref) async {
  final src = ref.watch(audioSourceProvider);
  if (src is LocalAudioSource) return src.scanArtists();
  final songs = await ref.watch(songLibraryProvider.future);
  return _artistsFromSongs(songs);
});

List<Album> _albumsFromSongs(List<Song> songs) {
  final byAlbum = <String, List<Song>>{};
  for (final s in songs) {
    byAlbum.putIfAbsent(s.album.isEmpty ? '未知专辑' : s.album, () => []).add(s);
  }
  return byAlbum.entries.map((e) {
    final first = e.value.first;
    return Album(
      id: 'album_${e.key.hashCode}',
      title: e.key,
      artist: first.albumArtist.isNotEmpty ? first.albumArtist : first.artist,
      year: first.year,
      coverUri: first.coverUri,
      songIds: e.value.map((s) => s.id).toList(),
    );
  }).toList();
}

List<Artist> _artistsFromSongs(List<Song> songs) {
  final byArtist = <String, List<Song>>{};
  for (final s in songs) {
    byArtist.putIfAbsent(s.artist.isEmpty ? '未知艺人' : s.artist, () => []).add(s);
  }
  return byArtist.entries.map((e) {
    return Artist(
      id: 'artist_${e.key.hashCode}',
      name: e.key,
      albumIds: const [],
      songIds: e.value.map((s) => s.id).toList(),
    );
  }).toList();
}

// ---------------------------------------------------------------------------
// Theme provider（运行时切换皮肤）
// ---------------------------------------------------------------------------

class ThemeNotifier extends StateNotifier<ThemeTokens> {
  ThemeNotifier() : super(liquidGlassTokens);

  String _currentSkinId = ThemeLoader.defaultSkinId;
  String get currentSkinId => _currentSkinId;

  void setSkin(String id) {
    _currentSkinId = id;
    state = ThemeLoader.builtin(id);
  }

  void setCustom(ThemeTokens tokens, {String id = 'custom'}) {
    _currentSkinId = id;
    state = tokens;
  }

  /// 切换背景预设（保留当前皮肤的玻璃参数，只换背景）
  void setBackgroundPreset(String presetId) {
    final preset = findPreset(presetId);
    if (preset == null) return;
    state = state.copyWith(
      bgPreset: presetId,
      bgImageUrl: null, // 切换预设清空自定义图片
      bgGradientColors: preset.gradient ?? state.bgGradientColors,
    );
  }

  /// 设置自定义背景图（本地路径或网络 URL）
  void setBackgroundImage(String? imageUrl) {
    state = state.copyWith(
      bgImageUrl: imageUrl,
      bgPreset: imageUrl == null ? state.bgPreset : 'custom',
    );
  }
}

final themeProvider = StateNotifierProvider<ThemeNotifier, ThemeTokens>((ref) {
  return ThemeNotifier();
});
