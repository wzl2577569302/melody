import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/icon_resolver.dart';
import '../../core/module_registry.dart';
import '../../core/providers.dart';
import '../../data/models.dart';
import '../../theme/cards/glass_surface.dart';
import '../../theme/tokens.dart';
import '../library/library_module.dart';
import '../playlist/playlist_module.dart';
import '../search/search_module.dart';
import '../settings/settings_module.dart';

/// MineModule —— "我的"页面（聚合曲库/歌单/搜索/收藏/设置入口）。
///
/// 设计参考酷狗概念版"我的"页：头部用户区 + 2×3 网格入口卡片 + 歌单列表。
/// 把原本作为独立 Tab 的 library / playlist / search / settings 收纳为子功能，
/// 底部导航精简到 2 个：我的 / AI管家。
class MineModule implements ModuleContract {
  @override
  ModuleDefinition definition() => ModuleDefinition(
        id: 'mine',
        title: '我的',
        iconToken: 'mine',
        selectedIconToken: 'mine_filled',
        pageBuilder: (_) => const MinePage(),
      );
}

class MinePage extends ConsumerWidget {
  const MinePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            t.spaceUnit * 2,
            t.spaceUnit * 1.5,
            t.spaceUnit * 2,
            // 底部留白：避开嵌入式 MiniPlayer + 导航栏
            t.spaceUnit * 14,
          ),
          children: [
            _Header(t: t),
            SizedBox(height: t.spaceUnit * 2),
            const _QuickEntries(),
            SizedBox(height: t.spaceUnit * 3),
            const _PlaylistSection(),
          ],
        ),
      ),
    );
  }
}

// -- 头部用户区 -----------------------------------------------------------

class _Header extends StatelessWidget {
  const _Header({required this.t});
  final ThemeTokens t;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: t.primary.withValues(alpha: 0.18),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.2),
              width: 0.8,
            ),
          ),
          alignment: Alignment.center,
          child: Icon(Icons.person_rounded, color: t.primary, size: 28),
        ),
        SizedBox(width: t.spaceUnit * 1.5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Melody',
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: t.spaceUnit * 0.2),
              Text(
                '本机音频 · 不出设备',
                style: TextStyle(color: t.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
        GlassSurface(
          radius: t.radiusXl,
          padding: EdgeInsets.symmetric(
            horizontal: t.spaceUnit * 1.5,
            vertical: t.spaceUnit * 0.8,
          ),
          child: Icon(Icons.notifications_outlined, color: t.textPrimary, size: 18),
        ),
      ],
    );
  }
}

// -- 2×2 入口网格 ---------------------------------------------------------

class _QuickEntries extends ConsumerWidget {
  const _QuickEntries();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(songLibraryProvider).valueOrNull ?? const <Song>[];
    final playlists = ref.watch(playlistsProvider).valueOrNull ?? const <Playlist>[];
    final favoriteCount = playlists
        .where((p) => p.type == 'favorite')
        .fold<int>(0, (acc, p) => acc + p.songIds.length);

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 2.1,
      children: [
        _EntryCard(
          icon: Icons.library_music_outlined,
          label: '本地曲库',
          count: '${songs.length} 首',
          onTap: () => _push(context, const LibraryPage()),
        ),
        _EntryCard(
          icon: Icons.queue_music_outlined,
          label: '我的歌单',
          count: '${playlists.length} 个',
          onTap: () => _push(context, const PlaylistPage()),
        ),
        _EntryCard(
          icon: Icons.search_outlined,
          label: '搜索',
          count: '歌曲/艺人/专辑',
          onTap: () => _push(context, const SearchPage()),
        ),
        _EntryCard(
          icon: Icons.favorite_outline,
          label: '我喜欢',
          count: '$favoriteCount 首',
          onTap: () => _push(context, const PlaylistPage()),
        ),
        _EntryCard(
          icon: Icons.settings_outlined,
          label: '设置',
          count: '主题/背景/连接',
          onTap: () => _push(context, const SettingsPage()),
        ),
      ],
    );
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => page),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.icon,
    required this.label,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return GlassSurface(
      onTap: onTap,
      radius: t.radiusLg,
      padding: EdgeInsets.symmetric(
        horizontal: t.spaceUnit * 1.5,
        vertical: t.spaceUnit * 1.2,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: t.primary.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(t.radiusSm),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: t.primary, size: 22),
          ),
          SizedBox(width: t.spaceUnit * 1.2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: t.spaceUnit * 0.2),
                Text(
                  count,
                  style: TextStyle(color: t.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: t.textSecondary, size: 20),
        ],
      ),
    );
  }
}

// -- 歌单列表区（保留原 playlist 模块的核心展示） --------------------------

class _PlaylistSection extends ConsumerWidget {
  const _PlaylistSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final async = ref.watch(playlistsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '我创建的歌单',
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            GlassSurface(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PlaylistPage()),
              ),
              radius: t.radiusXl,
              padding: EdgeInsets.symmetric(
                horizontal: t.spaceUnit * 1.2,
                vertical: t.spaceUnit * 0.6,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(resolveIconToken('add'), color: t.primary, size: 16),
                  SizedBox(width: t.spaceUnit * 0.3),
                  Text(
                    '新建',
                    style: TextStyle(
                      color: t.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: t.spaceUnit * 1.2),
        async.when(
          loading: () => Center(
            child: Padding(
              padding: EdgeInsets.all(t.spaceUnit * 3),
              child: CircularProgressIndicator(color: t.primary, strokeWidth: 2),
            ),
          ),
          error: (e, _) => GlassSurface(
            radius: t.radiusLg,
            padding: EdgeInsets.all(t.spaceUnit * 2),
            child: Text(
              '加载失败：$e',
              style: TextStyle(color: t.accent, fontSize: 12),
            ),
          ),
          data: (playlists) {
            if (playlists.isEmpty) {
              return GlassSurface(
                radius: t.radiusLg,
                padding: EdgeInsets.all(t.spaceUnit * 3),
                child: Column(
                  children: [
                    Icon(Icons.queue_music_outlined,
                        color: t.textSecondary, size: 32),
                    SizedBox(height: t.spaceUnit),
                    Text(
                      '还没有歌单\n点击右上角"新建"创建第一个',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.textSecondary, fontSize: 12, height: 1.5),
                    ),
                  ],
                ),
              );
            }
            return Column(
              children: playlists.map((p) {
                return Padding(
                  padding: EdgeInsets.only(bottom: t.spaceUnit),
                  child: GlassSurface(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PlaylistPage()),
                    ),
                    radius: t.radiusMd,
                    padding: EdgeInsets.symmetric(
                      horizontal: t.spaceUnit * 1.2,
                      vertical: t.spaceUnit,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: t.accent.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(t.radiusSm),
                          ),
                          alignment: Alignment.center,
                          child: Icon(Icons.queue_music_rounded,
                              color: t.accent, size: 20),
                        ),
                        SizedBox(width: t.spaceUnit * 1.2),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: t.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${p.songIds.length} 首',
                                style: TextStyle(
                                  color: t.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded,
                            color: t.textSecondary, size: 20),
                      ],
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}
