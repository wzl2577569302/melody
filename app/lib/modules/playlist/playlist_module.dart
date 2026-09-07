import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/icon_resolver.dart';
import '../../core/module_registry.dart';
import '../../core/providers.dart';
import '../../data/models.dart';
import '../../theme/cards/glass_surface.dart';
import '../../theme/cards/list_card.dart';
import '../../theme/cards/media_card.dart';
import '../../theme/cards/page_back_button.dart';
import '../../theme/tokens.dart';

/// PlaylistModule —— 歌单/收藏模块（client-spec §1）。
class PlaylistModule implements ModuleContract {
  @override
  ModuleDefinition definition() => ModuleDefinition(
        id: 'playlist',
        title: '歌单',
        iconToken: 'playlist',
        selectedIconToken: 'playlist_filled',
        pageBuilder: (_) => const PlaylistPage(),
      );
}

class PlaylistPage extends ConsumerWidget {
  const PlaylistPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final async = ref.watch(playlistsProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubPageHeader(
              title: '歌单',
              action: GlassSurface(
                onTap: () => _showCreateDialog(context, ref),
                radius: t.radiusXl,
                padding: EdgeInsets.symmetric(
                  horizontal: t.spaceUnit * 1.5,
                  vertical: t.spaceUnit * 0.8,
                ),
                child: Row(
                  children: [
                    Icon(resolveIconToken('add'), color: t.primary, size: 18),
                    SizedBox(width: t.spaceUnit * 0.4),
                    Text(
                      '新建',
                      style: TextStyle(color: t.primary, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: async.when(
                loading: () => Center(
                  child: CircularProgressIndicator(color: t.primary, strokeWidth: 2),
                ),
                error: (e, _) => _Empty(text: '读取失败：$e'),
                data: (list) {
                  if (list.isEmpty) return const _Empty(text: '还没有歌单\n点右上角新建一个');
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
                      childAspectRatio: 0.82,
                    ),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final pl = list[i];
                      return MediaCard(
                        title: pl.name,
                        subtitle: '${pl.songIds.length} 首',
                        fallbackCoverInitial: pl.type == 'favorite' ? '♥' : pl.name,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PlaylistDetailPage(playlist: pl),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateDialog(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final controller = TextEditingController();
        return AlertDialog(
          backgroundColor: Theme.of(ctx).extension<ThemeTokens>()!.surface,
          title: Text(
            '新建歌单',
            style: TextStyle(color: Theme.of(ctx).extension<ThemeTokens>()!.textPrimary),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: '歌单名称'),
            style: TextStyle(color: Theme.of(ctx).extension<ThemeTokens>()!.textPrimary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('创建'),
            ),
          ],
        );
      },
    );
    if (name == null || name.isEmpty) return;
    await ref.read(playlistRepoProvider).createPlaylist(name);
    ref.invalidate(playlistsProvider);
  }
}

class PlaylistDetailPage extends ConsumerWidget {
  const PlaylistDetailPage({super.key, required this.playlist});
  final Playlist playlist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final asyncSongs = ref.watch(songLibraryProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                t.spaceUnit * 1.5,
                t.spaceUnit,
                t.spaceUnit * 2,
                t.spaceUnit,
              ),
              child: Row(
                children: [
                  const PageBackButton(),
                  SizedBox(width: t.spaceUnit * 1.2),
                  Expanded(
                    child: Text(
                      playlist.name,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spaceUnit * 2),
              child: GlassSurface(
                onTap: () => _playAll(context, ref),
                radius: t.radiusLg,
                padding: EdgeInsets.symmetric(vertical: t.spaceUnit * 1.2),
                child: Text(
                  '播放全部（${playlist.songIds.length}）',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.primary, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            SizedBox(height: t.spaceUnit),
            Expanded(
              child: asyncSongs.when(
                loading: () => Center(
                  child: CircularProgressIndicator(color: t.primary, strokeWidth: 2),
                ),
                error: (e, _) => _Empty(text: '读取失败：$e'),
                data: (allSongs) {
                  final inPl = allSongs
                      .where((s) => playlist.songIds.contains(s.id))
                      .toList();
                  if (inPl.isEmpty) {
                    return const _Empty(text: '歌单内暂无可播放曲目\n（本机未匹配到对应歌曲）');
                  }
                  return ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      t.spaceUnit * 2,
                      0,
                      t.spaceUnit * 2,
                      t.spaceUnit * 4,
                    ),
                    itemCount: inPl.length,
                    itemBuilder: (_, i) {
                      final s = inPl[i];
                      return Padding(
                        padding: EdgeInsets.only(bottom: t.spaceUnit),
                        child: ListCard(
                          title: s.title,
                          subtitle: '${s.artist} · ${s.album}',
                          fallbackCoverInitial: s.title,
                          onTap: () {
                            ref.read(audioPlayerServiceProvider).playQueue(
                                  inPl,
                                  startIndex: i,
                                  source: 'playlist:${playlist.id}',
                                );
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _playAll(BuildContext context, WidgetRef ref) async {
    final songs = await ref.read(songLibraryProvider.future);
    final inPl = songs.where((s) => playlist.songIds.contains(s.id)).toList();
    if (inPl.isEmpty) return;
    ref.read(audioPlayerServiceProvider).playQueue(inPl, source: 'playlist:${playlist.id}');
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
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
