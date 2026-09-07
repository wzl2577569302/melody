import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/module_registry.dart';
import '../../core/providers.dart';
import '../../data/models.dart';
import '../../theme/cards/glass_surface.dart';
import '../../theme/cards/list_card.dart';
import '../../theme/cards/media_card.dart';
import '../../theme/cards/page_back_button.dart';
import '../../theme/tokens.dart';

/// LibraryModule —— 曲库模块（client-spec §1）。
///
/// 四视图：歌曲 / 专辑 / 艺人 / 文件夹（MVP 至少歌曲列表；这里实现歌曲/专辑/艺人，
/// 文件夹视图留占位）。
class LibraryModule implements ModuleContract {
  @override
  ModuleDefinition definition() => ModuleDefinition(
        id: 'library',
        title: '曲库',
        iconToken: 'library',
        selectedIconToken: 'library_filled',
        pageBuilder: (_) => const LibraryPage(),
      );
}

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  _LibraryView _view = _LibraryView.songs;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SubPageHeader(title: '曲库'),
            _ViewSwitcher(
              current: _view,
              onChanged: (v) => setState(() => _view = v),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async => ref.refresh(songLibraryProvider.future),
                child: switch (_view) {
                  _LibraryView.songs => const _SongsView(),
                  _LibraryView.albums => const _AlbumsView(),
                  _LibraryView.artists => const _ArtistsView(),
                  _LibraryView.folders => const _FoldersView(),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _LibraryView { songs, albums, artists, folders }

class _ViewSwitcher extends StatelessWidget {
  const _ViewSwitcher({required this.current, required this.onChanged});
  final _LibraryView current;
  final void Function(_LibraryView) onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    final items = [
      ('歌曲', _LibraryView.songs),
      ('专辑', _LibraryView.albums),
      ('艺人', _LibraryView.artists),
      ('文件夹', _LibraryView.folders),
    ];
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.spaceUnit * 2),
      child: GlassSurface(
        radius: t.radiusXl,
        padding: EdgeInsets.all(t.spaceUnit * 0.4),
        child: Row(
          children: items.map((it) {
            final selected = current == it.$2;
            return Expanded(
              child: GestureDetector(
                onTap: () => onChanged(it.$2),
                child: GlassSurface(
                  radius: t.radiusXl,
                  opacity: selected ? t.glassOpacity + 0.15 : 0,
                  padding: EdgeInsets.symmetric(vertical: t.spaceUnit * 0.8),
                  child: Text(
                    it.$1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: selected ? t.primary : t.textSecondary,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

// -- 歌曲视图 -------------------------------------------------------------

class _SongsView extends ConsumerWidget {
  const _SongsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final asyncSongs = ref.watch(songLibraryProvider);
    return asyncSongs.when(
      loading: () => Center(
        child: CircularProgressIndicator(color: t.primary, strokeWidth: 2),
      ),
      error: (e, _) => _EmptyState(text: '扫描失败：$e'),
      data: (songs) {
        if (songs.isEmpty) {
          return const _EmptyState(text: '未找到本地音乐\n请到系统设置授予音频读取权限');
        }
        return ListView.builder(
          padding: EdgeInsets.fromLTRB(
            t.spaceUnit * 2,
            t.spaceUnit,
            t.spaceUnit * 2,
            t.spaceUnit * 12, // 给 mini player 留空间
          ),
          itemCount: songs.length,
          itemBuilder: (_, i) {
            final s = songs[i];
            return Padding(
              padding: EdgeInsets.only(bottom: t.spaceUnit),
              child: ListCard(
                title: s.title,
                subtitle: '${s.artist} · ${s.album}',
                coverUri: s.coverUri,
                fallbackCoverInitial: s.title,
                trailing: Text(
                  _formatDuration(s.durationMs),
                  style: TextStyle(color: t.textSecondary, fontSize: 12),
                ),
                onTap: () {
                  // 直接调 player service（持有完整 Song 含 path，可直接播放）。
                  // event_bus 的 PlayQueueEvent 保留给"仅传 id"的跨模块场景使用。
                  ref.read(audioPlayerServiceProvider).playQueue(
                        songs,
                        startIndex: i,
                        source: 'library',
                      );
                },
              ),
            );
          },
        );
      },
    );
  }
}

// -- 专辑视图 -------------------------------------------------------------

class _AlbumsView extends ConsumerWidget {
  const _AlbumsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final async = ref.watch(albumLibraryProvider);
    return async.when(
      loading: () => Center(
        child: CircularProgressIndicator(color: t.primary, strokeWidth: 2),
      ),
      error: (e, _) => _EmptyState(text: '扫描失败：$e'),
      data: (albums) {
        if (albums.isEmpty) return const _EmptyState(text: '无专辑');
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(
            t.spaceUnit * 2,
            t.spaceUnit,
            t.spaceUnit * 2,
            t.spaceUnit * 12,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: t.spaceUnit * 1.5,
            crossAxisSpacing: t.spaceUnit * 1.5,
            childAspectRatio: 0.78,
          ),
          itemCount: albums.length,
          itemBuilder: (_, i) {
            final a = albums[i];
            return MediaCard(
              title: a.title,
              subtitle: a.artist,
              coverUri: a.coverUri,
              fallbackCoverInitial: a.title,
              onTap: () => _playAlbum(context, ref, a),
            );
          },
        );
      },
    );
  }

  void _playAlbum(BuildContext context, WidgetRef ref, Album album) async {
    final songs = await ref.read(songLibraryProvider.future);
    final albumSongs = songs.where((s) => album.songIds.contains(s.id)).toList();
    if (albumSongs.isEmpty) return;
    ref.read(audioPlayerServiceProvider).playQueue(albumSongs, source: 'library:album:${album.id}');
  }
}

// -- 艺人视图 -------------------------------------------------------------

class _ArtistsView extends ConsumerWidget {
  const _ArtistsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final async = ref.watch(artistLibraryProvider);
    return async.when(
      loading: () => Center(
        child: CircularProgressIndicator(color: t.primary, strokeWidth: 2),
      ),
      error: (e, _) => _EmptyState(text: '扫描失败：$e'),
      data: (artists) {
        if (artists.isEmpty) return const _EmptyState(text: '无艺人');
        return ListView.builder(
          padding: EdgeInsets.fromLTRB(
            t.spaceUnit * 2,
            t.spaceUnit,
            t.spaceUnit * 2,
            t.spaceUnit * 12,
          ),
          itemCount: artists.length,
          itemBuilder: (_, i) {
            final a = artists[i];
            return Padding(
              padding: EdgeInsets.only(bottom: t.spaceUnit),
              child: ListCard(
                title: a.name,
                subtitle: '${a.songIds.length} 首',
                coverUri: null,
                fallbackCoverInitial: a.name,
                onTap: () async {
                  final songs = await ref.read(songLibraryProvider.future);
                  final list = songs.where((s) => a.songIds.contains(s.id)).toList();
                  if (list.isEmpty) return;
                  ref.read(audioPlayerServiceProvider).playQueue(list, source: 'library:artist:${a.id}');
                },
              ),
            );
          },
        );
      },
    );
  }
}

// -- 文件夹视图（MVP 占位） -----------------------------------------------

class _FoldersView extends StatelessWidget {
  const _FoldersView();

  @override
  Widget build(BuildContext context) {
    return const _EmptyState(text: '文件夹视图\n（阶段2 实现）');
  }
}

// -- 通用 -----------------------------------------------------------------

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.spaceUnit * 4),
        child: GlassSurface(
          radius: t.radiusLg,
          padding: EdgeInsets.all(t.spaceUnit * 3),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: t.textSecondary, fontSize: 13, height: 1.6),
          ),
        ),
      ),
    );
  }
}

String _formatDuration(int ms) {
  final s = (ms / 1000).floor();
  final m = (s / 60).floor();
  final ss = s % 60;
  return '$m:${ss.toString().padLeft(2, '0')}';
}
