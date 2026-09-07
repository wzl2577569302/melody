import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/icon_resolver.dart';
import 'core/module_registry.dart';
import 'core/providers.dart';
import 'data/models.dart';
import 'modules/player/player_module.dart';
import 'modules/registry.dart';
import 'theme/cards/glass_surface.dart';
import 'theme/tokens.dart';

/// MelodyApp —— 应用入口（client-spec §1 app.dart）。
///
/// 职责：
/// 1. 加载 theme（[themeProvider]）→ 构建 ThemeData（含 [ThemeTokens] extension）。
/// 2. 启动 [ModuleRegistry] → 读 `module_config.yaml` → 动态生成底部 Tab。
/// 3. **MiniPlayer 嵌入导航栏顶部**（与导航栏共享玻璃背景，形成一体化）。
/// 4. **可自定义背景层**：根据 [ThemeTokens.bgPreset] / [ThemeTokens.bgImageUrl]
///    渲染渐变或图片背景，玻璃组件透过该背景呈现 Liquid Glass 效果。
class MelodyApp extends ConsumerWidget {
  const MelodyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = ref.watch(themeProvider);
    final theme = _buildTheme(tokens);
    return MaterialApp(
      title: 'Melody',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: const _HomeShell(),
    );
  }

  ThemeData _buildTheme(ThemeTokens tokens) {
    final isDark = tokens.background.computeLuminance() < 0.5;
    final base = isDark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: Colors.transparent,
      colorScheme: base.colorScheme.copyWith(
        primary: tokens.primary,
        secondary: tokens.accent,
        surface: tokens.surface,
        onPrimary: tokens.onPrimary,
        onSurface: tokens.textPrimary,
      ),
      extensions: [tokens],
    );
  }
}

// ---------------------------------------------------------------------------
// 模块注册表 providers
// ---------------------------------------------------------------------------

final moduleRegistryProvider = Provider<ModuleRegistry>((ref) {
  final reg = ModuleRegistry();
  registerAllModules(reg);
  return reg;
});

/// 当前启用的模块列表（按 module_config.yaml 的 order 排序）。
/// 改 yaml 某模块 enabled:false → 该 Tab 消失且不崩。
final enabledModulesProvider = FutureProvider<List<ModuleDefinition>>((ref) async {
  final reg = ref.watch(moduleRegistryProvider);
  final bus = ref.watch(eventBusProvider);
  final ctx = ModuleContext(bus);
  return reg.loadEnabled(ctx: ctx);
});

// ---------------------------------------------------------------------------
// 主框架：动态底部导航 + 嵌入式 MiniPlayer
// ---------------------------------------------------------------------------

class _HomeShell extends ConsumerWidget {
  const _HomeShell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(themeProvider);
    final async = ref.watch(enabledModulesProvider);
    return Stack(
      children: [
        // 底层：可自定义背景（渐变或图片）
        _BackgroundLayer(t: t),
        // 上层：模块内容
        async.when(
          loading: () => _Loading(t: t),
          error: (e, _) => _LoadError(t: t, message: '$e'),
          data: (modules) {
            if (modules.isEmpty) {
              return _LoadError(t: t, message: '没有启用的模块\n请检查 module_config.yaml');
            }
            return _MainScaffold(modules: modules);
          },
        ),
      ],
    );
  }
}

/// 背景层 —— 根据 [ThemeTokens.bgPreset] / [ThemeTokens.bgImageUrl] 渲染。
///
/// - bgImageUrl 非空：渲染网络/本地图片背景（带暗化遮罩提升文字可读性）
/// - 否则：渲染 bgGradientColors 多层渐变 + 主题色光晕
class _BackgroundLayer extends StatelessWidget {
  const _BackgroundLayer({required this.t});
  final ThemeTokens t;

  @override
  Widget build(BuildContext context) {
    if (t.bgImageUrl != null && t.bgImageUrl!.isNotEmpty) {
      return Stack(
        children: [
          Positioned.fill(
            child: Image.network(
              t.bgImageUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _gradientBackground(),
            ),
          ),
          // 暗化遮罩（保证文字可读）
          Positioned.fill(
            child: Container(color: Colors.black.withValues(alpha: 0.3)),
          ),
        ],
      );
    }
    return _gradientBackground();
  }

  Widget _gradientBackground() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: t.bgGradientColors,
        ),
      ),
      child: Stack(
        children: [
          // 主题色光晕 1（左上）
          Positioned(
            left: -100,
            top: -100,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: t.primary.withValues(alpha: 0.12),
              ),
            ),
          ),
          // 主题色光晕 2（右下）
          Positioned(
            right: -120,
            bottom: -120,
            child: Container(
              width: 500,
              height: 500,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: t.accent.withValues(alpha: 0.10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MainScaffold extends ConsumerStatefulWidget {
  const _MainScaffold({required this.modules});
  final List<ModuleDefinition> modules;

  @override
  ConsumerState<_MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<_MainScaffold> {
  int _index = 0;

  void _goToPlayerTab() {
    final playerIdx = widget.modules.indexWhere((m) => m.id == 'player');
    if (playerIdx >= 0) {
      setState(() => _index = playerIdx);
    } else {
      // player 模块未启用为 Tab 时，跳转全屏播放页
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const PlayerPage()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final modules = widget.modules;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: IndexedStack(
        index: _index.clamp(0, modules.length - 1),
        children: modules.map((m) => m.pageBuilder(context)).toList(),
      ),
      // 嵌入式 MiniPlayer + 底部导航栏共享一块玻璃背景
      bottomNavigationBar: _EmbeddedPlayerNav(
        modules: modules,
        currentIndex: _index.clamp(0, modules.length - 1),
        onTap: (i) => setState(() => _index = i),
        onTapExpand: _goToPlayerTab,
      ),
    );
  }
}

/// 嵌入式播放器 + 导航栏一体化组件。
///
/// 结构（自上而下）：
/// ```
/// GlassSurface (共享玻璃背景)
///  ├─ MiniPlayer (薄条，无歌时折叠为 SizedBox.shrink)
///  ├─ 分隔细线
///  └─ BottomNavigationBar (Tab 项)
/// ```
/// 设计参考：Harmonoid 式 Stack 布局 + 酷狗概念版"导航栏紧贴播放器"。
class _EmbeddedPlayerNav extends ConsumerWidget {
  const _EmbeddedPlayerNav({
    required this.modules,
    required this.currentIndex,
    required this.onTap,
    required this.onTapExpand,
  });

  final List<ModuleDefinition> modules;
  final int currentIndex;
  final void Function(int) onTap;
  final VoidCallback onTapExpand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final async = ref.watch(playerStateProvider);
    final snap = async.valueOrNull;
    final song = snap?.song;
    final playing = snap?.playing ?? false;
    final pos = snap?.positionMs ?? 0;
    final dur = snap?.durationMs ?? 0;
    final progress = dur <= 0 ? 0.0 : (pos / dur).clamp(0.0, 1.0);

    return GlassSurface(
      margin: EdgeInsets.fromLTRB(t.spaceUnit, 0, t.spaceUnit, t.spaceUnit),
      radius: t.radiusXl,
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 嵌入式 MiniPlayer：无歌时折叠
          if (song != null)
            _EmbeddedMiniPlayer(
              song: song,
              playing: playing,
              progress: progress,
              onTapExpand: onTapExpand,
              onToggle: () =>
                  ref.read(audioPlayerServiceProvider).toggle(),
              onNext: () =>
                  ref.read(audioPlayerServiceProvider).next(userTriggered: true),
            ),
          // 分隔细线（仅当 MiniPlayer 可见时显示）
          if (song != null)
            Container(
              height: 0.5,
              margin: EdgeInsets.symmetric(horizontal: t.spaceUnit * 1.5),
              color: t.divider,
            ),
          // 底部导航 Tab
          BottomNavigationBar(
            currentIndex: currentIndex,
            onTap: onTap,
            type: BottomNavigationBarType.fixed,
            backgroundColor: Colors.transparent,
            elevation: 0,
            selectedItemColor: t.primary,
            unselectedItemColor: t.textSecondary,
            selectedFontSize: 11,
            unselectedFontSize: 11,
            showUnselectedLabels: true,
            items: modules
                .map((m) => BottomNavigationBarItem(
                      icon: Icon(resolveIconToken(m.iconToken)),
                      activeIcon:
                          Icon(resolveIconToken(m.selectedIconToken ?? m.iconToken)),
                      label: m.title,
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }
}

/// 嵌入式 MiniPlayer —— 紧凑薄条形态，无独立玻璃背景（与导航栏共享）。
class _EmbeddedMiniPlayer extends StatelessWidget {
  const _EmbeddedMiniPlayer({
    required this.song,
    required this.playing,
    required this.progress,
    required this.onTapExpand,
    required this.onToggle,
    required this.onNext,
  });

  final Song song;
  final bool playing;
  final double progress;
  final VoidCallback onTapExpand;
  final VoidCallback onToggle;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return GestureDetector(
      onTap: onTapExpand,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          t.spaceUnit * 1.5,
          t.spaceUnit * 0.9,
          t.spaceUnit * 0.6,
          t.spaceUnit * 0.6,
        ),
        child: Row(
          children: [
            Container(
              width: t.spaceUnit * 4.2,
              height: t.spaceUnit * 4.2,
              decoration: BoxDecoration(
                color: t.primary.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(t.radiusSm),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.music_note_rounded, color: t.primary, size: 18),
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
                  const SizedBox(height: 2),
                  // 进度条替代副标题，更紧凑
                  ClipRRect(
                    borderRadius: const BorderRadius.all(Radius.circular(2)),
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
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(
                resolveIconToken(playing ? 'pause' : 'play'),
                color: t.textPrimary,
                size: 22,
              ),
              onPressed: onToggle,
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(resolveIconToken('next'), color: t.textPrimary, size: 22),
              onPressed: onNext,
            ),
          ],
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.t});
  final ThemeTokens t;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: CircularProgressIndicator(color: t.primary, strokeWidth: 2),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.t, required this.message});
  final ThemeTokens t;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.spaceUnit * 4),
        child: GlassSurface(
          radius: t.radiusLg,
          padding: EdgeInsets.all(t.spaceUnit * 3),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: t.textSecondary, height: 1.6),
          ),
        ),
      ),
    );
  }
}
