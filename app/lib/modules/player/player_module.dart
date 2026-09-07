import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/event_bus.dart';
import '../../core/icon_resolver.dart';
import '../../core/module_registry.dart';
import '../../core/providers.dart';
import '../../data/models.dart';
import '../../player/audio_player_service.dart';
import '../../theme/cards/glass_surface.dart';
import '../../theme/tokens.dart';

/// PlayerModule —— 播放器模块（client-spec §1）。
///
/// pageBuilder 返回全屏播放页 [PlayerPage]；mini player 由 app 宿主层叠加渲染。
class PlayerModule implements ModuleContract {
  @override
  ModuleDefinition definition() => ModuleDefinition(
        id: 'player',
        title: '播放',
        iconToken: 'player',
        selectedIconToken: 'player_filled',
        pageBuilder: (_) => const PlayerPage(),
      );
}

/// 当前播放器状态快照（StreamProvider 包装）。
final playerStateProvider = StreamProvider<PlayerStateSnapshot>((ref) {
  return ref.watch(audioPlayerServiceProvider).stateStream;
});

// =========================================================================
// 全屏播放页
// =========================================================================

class PlayerPage extends ConsumerWidget {
  const PlayerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final async = ref.watch(playerStateProvider);
    final snap = async.valueOrNull;

    final song = snap?.song;
    final playing = snap?.playing ?? false;
    final pos = snap?.positionMs ?? 0;
    final dur = snap?.durationMs ?? 0;
    final mode = snap?.mode ?? PlayMode.sequence;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.spaceUnit * 2),
          child: Column(
            children: [
              SizedBox(height: t.spaceUnit * 2),
              const _TopBar(),
              SizedBox(height: t.spaceUnit * 3),
              Expanded(child: _BigCover(song: song)),
              SizedBox(height: t.spaceUnit * 3),
              _Meta(song: song, isFavorite: false),
              SizedBox(height: t.spaceUnit * 2),
              _ProgressBar(
                positionMs: pos,
                durationMs: dur,
                onChanged: (ms) =>
                    ref.read(audioPlayerServiceProvider).seekTo(ms),
              ),
              SizedBox(height: t.spaceUnit * 3),
              _Controls(playing: playing, mode: mode),
              SizedBox(height: t.spaceUnit * 4),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    final canPop = Navigator.of(context).canPop();
    return Row(
      children: [
        // 作为 tab 根页面（canPop=false）时不显示返回按钮，保持布局对称
        SizedBox(
          width: 48,
          child: canPop
              ? IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(resolveIconToken('back'), color: t.textPrimary),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(
          child: Text(
            '正在播放',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: t.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        SizedBox(
          width: 48,
          child: IconButton(
            onPressed: () => _showQueueSheet(context),
            icon: Icon(Icons.queue_music, color: t.textPrimary),
          ),
        ),
      ],
    );
  }

  void _showQueueSheet(BuildContext context) {
    final container = ProviderScope.containerOf(context, listen: false);
    final svc = container.read(audioPlayerServiceProvider);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _QueueSheet(svc: svc),
    );
  }
}

class _BigCover extends StatelessWidget {
  const _BigCover({required this.song});
  final Song? song;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    final initial = (song?.title.isEmpty ?? true) ? '♪' : song!.title[0];
    return GlassSurface(
      radius: t.radiusXl,
      padding: EdgeInsets.zero,
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          decoration: BoxDecoration(
            color: t.accent.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(t.radiusXl),
          ),
          alignment: Alignment.center,
          child: Text(
            initial.toUpperCase(),
            style: TextStyle(
              color: t.accent,
              fontSize: 96,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.song, required this.isFavorite});
  final Song? song;
  final bool isFavorite;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                song?.title ?? '未在播放',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: t.spaceUnit * 0.3),
              Text(
                song == null
                    ? '选择一首歌开始'
                    : '${song!.artist} · ${song!.album}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: t.textSecondary, fontSize: 14),
              ),
            ],
          ),
        ),
        IconButton(
          icon: Icon(
            resolveIconToken(isFavorite ? 'favorite' : 'favorite_outline'),
            color: isFavorite ? t.accent : t.textSecondary,
          ),
          onPressed: song == null
              ? null
              : () {
                  final container =
                      ProviderScope.containerOf(context, listen: false);
                  final bus = container.read(eventBusProvider);
                  bus.fire(FavoriteToggleEvent(song!.id, favorite: !isFavorite));
                },
        ),
      ],
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({
    required this.positionMs,
    required this.durationMs,
    required this.onChanged,
  });

  final int positionMs;
  final int durationMs;
  final void Function(int) onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    final dur = durationMs <= 0 ? 1 : durationMs;
    return Column(
      children: [
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 4,
            activeTrackColor: t.primary,
            inactiveTrackColor: t.divider,
            thumbColor: t.primary,
            overlayColor: t.primary.withValues(alpha: 0.18),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
          ),
          child: Slider(
            value: positionMs.clamp(0, dur).toDouble(),
            max: dur.toDouble(),
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: t.spaceUnit),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _fmt(positionMs),
                style: TextStyle(color: t.textSecondary, fontSize: 11),
              ),
              Text(
                _fmt(durationMs),
                style: TextStyle(color: t.textSecondary, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _fmt(int ms) {
    final s = (ms / 1000).floor();
    final m = (s / 60).floor();
    return '$m:${(s % 60).toString().padLeft(2, '0')}';
  }
}

class _Controls extends ConsumerWidget {
  const _Controls({required this.playing, required this.mode});
  final bool playing;
  final PlayMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final svc = ref.read(audioPlayerServiceProvider);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          icon: Icon(
            resolveIconToken(switch (mode) {
              PlayMode.sequence => 'repeat',
              PlayMode.shuffle => 'shuffle',
              PlayMode.repeatOne => 'repeat_one',
            }),
            color: mode == PlayMode.sequence ? t.textSecondary : t.primary,
          ),
          onPressed: () => svc.cycleMode(),
        ),
        IconButton(
          iconSize: 36,
          icon: Icon(resolveIconToken('previous'), color: t.textPrimary),
          onPressed: () => svc.previous(),
        ),
        GestureDetector(
          onTap: () => svc.toggle(),
          child: GlassSurface(
            radius: t.radiusXl,
            padding: EdgeInsets.all(t.spaceUnit * 2.2),
            opacity: t.glassOpacity + 0.1,
            child: Icon(
              resolveIconToken(playing ? 'pause' : 'play'),
              color: t.primary,
              size: 36,
            ),
          ),
        ),
        IconButton(
          iconSize: 36,
          icon: Icon(resolveIconToken('next'), color: t.textPrimary),
          onPressed: () => svc.next(userTriggered: true),
        ),
        IconButton(
          icon: Icon(Icons.playlist_add, color: t.textSecondary),
          onPressed: () {
            final song = svc.currentSong;
            if (song == null) return;
            ref.read(eventBusProvider).fire(AddToPlaylistEvent([song.id]));
          },
        ),
      ],
    );
  }
}

// =========================================================================
// 队列面板
// =========================================================================

class _QueueSheet extends StatelessWidget {
  const _QueueSheet({required this.svc});
  final AudioPlayerService svc;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    final queue = svc.queue;
    final idx = svc.currentIndex;
    return GlassSurface(
      margin: EdgeInsets.all(t.spaceUnit * 2),
      radius: t.radiusXl,
      padding: EdgeInsets.all(t.spaceUnit * 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '播放队列',
            style: TextStyle(
              color: t.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: t.spaceUnit * 1.5),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: queue.length,
              itemBuilder: (_, i) {
                final s = queue[i];
                final active = i == idx;
                return ListTile(
                  dense: true,
                  title: Text(
                    s.title,
                    style: TextStyle(
                      color: active ? t.primary : t.textPrimary,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(s.artist, style: TextStyle(color: t.textSecondary, fontSize: 12)),
                  onTap: () => svc.playSongById(s.id, source: 'queue'),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// MiniPlayer —— 由 app 宿主层在底部 Tab 上方叠加渲染
// =========================================================================

class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key, required this.onTapExpand});

  final VoidCallback onTapExpand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final async = ref.watch(playerStateProvider);
    final snap = async.valueOrNull;
    final song = snap?.song;
    if (song == null) return const SizedBox.shrink();

    final playing = snap?.playing ?? false;
    final pos = snap?.positionMs ?? 0;
    final dur = snap?.durationMs ?? 0;
    final progress = dur <= 0 ? 0.0 : (pos / dur).clamp(0.0, 1.0);

    return GestureDetector(
      onTap: onTapExpand,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          t.spaceUnit * 1.5,
          0,
          t.spaceUnit * 1.5,
          t.spaceUnit,
        ),
        child: GlassSurface(
          radius: t.radiusLg,
          padding: EdgeInsets.symmetric(
            horizontal: t.spaceUnit * 1.5,
            vertical: t.spaceUnit * 0.9,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: t.spaceUnit * 4.5,
                    height: t.spaceUnit * 4.5,
                    decoration: BoxDecoration(
                      color: t.primary.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(t.radiusSm),
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.music_note, color: t.primary, size: 20),
                  ),
                  SizedBox(width: t.spaceUnit * 1.2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: t.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.textSecondary, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      resolveIconToken(playing ? 'pause' : 'play'),
                      color: t.textPrimary,
                      size: 22,
                    ),
                    onPressed: () =>
                        ref.read(audioPlayerServiceProvider).toggle(),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(resolveIconToken('next'), color: t.textPrimary, size: 22),
                    onPressed: () =>
                        ref.read(audioPlayerServiceProvider).next(userTriggered: true),
                  ),
                ],
              ),
              SizedBox(height: t.spaceUnit * 0.6),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 2,
                  backgroundColor: t.divider,
                  valueColor: AlwaysStoppedAnimation(t.primary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
