import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/module_registry.dart';
import '../../core/providers.dart';
import '../../theme/background_presets.dart';
import '../../theme/cards/glass_surface.dart';
import '../../theme/cards/page_back_button.dart';
import '../../theme/theme_loader.dart';
import '../../theme/tokens.dart';

/// SettingsModule —— 设置模块（client-spec §1 / §9）。
///
/// 含：主题/皮肤切换入口 + agent 配置入口（baseUrl / token）。
class SettingsModule implements ModuleContract {
  @override
  ModuleDefinition definition() => ModuleDefinition(
        id: 'settings',
        title: '设置',
        iconToken: 'settings',
        selectedIconToken: 'settings_filled',
        pageBuilder: (_) => const SettingsPage(),
      );
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            t.spaceUnit * 1.5,
            t.spaceUnit * 1.5,
            t.spaceUnit * 2,
            t.spaceUnit * 12,
          ),
          children: [
            Row(
              children: [
                const PageBackButton(),
                SizedBox(width: t.spaceUnit * 1.2),
                Text(
                  '设置',
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            SizedBox(height: t.spaceUnit * 2),
            const _SectionTitle(text: '主题皮肤'),
            SizedBox(height: t.spaceUnit),
            const _SkinSwitcher(),
            SizedBox(height: t.spaceUnit * 3),
            const _SectionTitle(text: '背景'),
            SizedBox(height: t.spaceUnit),
            const _BackgroundSwitcher(),
            SizedBox(height: t.spaceUnit * 3),
            const _SectionTitle(text: 'AI 管家连接'),
            SizedBox(height: t.spaceUnit),
            const _AgentConfigCard(),
            SizedBox(height: t.spaceUnit * 3),
            const _SectionTitle(text: '数据'),
            SizedBox(height: t.spaceUnit),
            const _DataCard(),
            SizedBox(height: t.spaceUnit * 3),
            const _SectionTitle(text: '关于'),
            SizedBox(height: t.spaceUnit),
            GlassSurface(
              radius: t.radiusMd,
              padding: EdgeInsets.all(t.spaceUnit * 1.5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Melody · MVP',
                    style: TextStyle(color: t.textPrimary, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: t.spaceUnit * 0.3),
                  Text(
                    '全面模块化 · 液态玻璃 · 本机音频不出设备\n合规：不下载/不解密平台加密音频',
                    style: TextStyle(color: t.textSecondary, fontSize: 12, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return Text(
      text,
      style: TextStyle(
        color: t.textSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    );
  }
}

// -- 皮肤切换 -------------------------------------------------------------

class _SkinSwitcher extends ConsumerWidget {
  const _SkinSwitcher();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final current = ref.watch(themeProvider.notifier).currentSkinId;
    return GlassSurface(
      radius: t.radiusLg,
      padding: EdgeInsets.all(t.spaceUnit * 1.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '当前：$current',
            style: TextStyle(color: t.textSecondary, fontSize: 12),
          ),
          SizedBox(height: t.spaceUnit * 1.2),
          Wrap(
            spacing: t.spaceUnit,
            runSpacing: t.spaceUnit,
            children: ThemeLoader.builtinSkins.keys.map((id) {
              final tokens = ThemeLoader.builtin(id);
              final selected = id == current;
              return GestureDetector(
                onTap: () => ref.read(themeProvider.notifier).setSkin(id),
                child: GlassSurface(
                  radius: t.radiusXl,
                  padding: EdgeInsets.symmetric(
                    horizontal: t.spaceUnit * 1.5,
                    vertical: t.spaceUnit * 0.9,
                  ),
                  opacity: selected ? t.glassOpacity + 0.2 : t.glassOpacity,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: tokens.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      SizedBox(width: t.spaceUnit),
                      Text(
                        id,
                        style: TextStyle(
                          color: selected ? t.primary : t.textPrimary,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          SizedBox(height: t.spaceUnit * 1.2),
          Text(
            '切换皮肤后整体视觉随之变化（验证"UI 不写死"）。\n'
            '用户自制皮肤 = 提供另一套 token JSON，由 ThemeLoader 加载。',
            style: TextStyle(color: t.textSecondary, fontSize: 11, height: 1.5),
          ),
        ],
      ),
    );
  }
}

// -- 背景切换 -------------------------------------------------------------

class _BackgroundSwitcher extends ConsumerWidget {
  const _BackgroundSwitcher();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final currentPreset = ref.watch(themeProvider).bgPreset;
    return GlassSurface(
      radius: t.radiusLg,
      padding: EdgeInsets.all(t.spaceUnit * 1.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '当前：$currentPreset',
            style: TextStyle(color: t.textSecondary, fontSize: 12),
          ),
          SizedBox(height: t.spaceUnit * 1.2),
          Wrap(
            spacing: t.spaceUnit,
            runSpacing: t.spaceUnit,
            children: kBackgroundPresets.map((preset) {
              final selected = preset.id == currentPreset;
              return GestureDetector(
                onTap: () =>
                    ref.read(themeProvider.notifier).setBackgroundPreset(preset.id),
                child: GlassSurface(
                  radius: t.radiusXl,
                  padding: EdgeInsets.symmetric(
                    horizontal: t.spaceUnit * 1.5,
                    vertical: t.spaceUnit * 0.9,
                  ),
                  opacity: selected ? t.glassOpacity + 0.2 : t.glassOpacity,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: preset.gradient!,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3),
                            width: 0.8,
                          ),
                        ),
                      ),
                      SizedBox(width: t.spaceUnit),
                      Text(
                        preset.label,
                        style: TextStyle(
                          color: selected ? t.primary : t.textPrimary,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          SizedBox(height: t.spaceUnit * 1.2),
          Text(
            '切换背景后玻璃组件透出不同色调（Liquid Glass 核心体验）。',
            style: TextStyle(color: t.textSecondary, fontSize: 11, height: 1.5),
          ),
        ],
      ),
    );
  }
}

// -- Agent 配置 -----------------------------------------------------------

class _AgentConfigCard extends ConsumerStatefulWidget {
  const _AgentConfigCard();

  @override
  ConsumerState<_AgentConfigCard> createState() => _AgentConfigCardState();
}

class _AgentConfigCardState extends ConsumerState<_AgentConfigCard> {
  late final TextEditingController _baseCtrl;
  late final TextEditingController _tokenCtrl;
  String? _healthResult;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    final cfg = ref.read(agentConfigStoreProvider).config;
    _baseCtrl = TextEditingController(text: cfg.baseUrl);
    _tokenCtrl = TextEditingController(text: cfg.token);
  }

  @override
  void dispose() {
    _baseCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref.read(agentConfigStoreProvider).update(
          ref.read(agentConfigStoreProvider).config.copyWith(
                baseUrl: _baseCtrl.text.trim(),
                token: _tokenCtrl.text.trim(),
              ),
        );
    if (!mounted) return;
    final t = Theme.of(context).tokens;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已保存', style: TextStyle(color: t.textPrimary)),
        backgroundColor: t.surface,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _checkHealth() async {
    setState(() {
      _checking = true;
      _healthResult = null;
    });
    final client = ref.read(agentClientProvider);
    final provider = await client.health();
    setState(() {
      _checking = false;
      _healthResult = provider == null ? '连接失败' : '在线 · provider=$provider';
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return GlassSurface(
      radius: t.radiusLg,
      padding: EdgeInsets.all(t.spaceUnit * 1.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Field(label: 'Base URL', controller: _baseCtrl, hint: 'http://localhost:8080'),
          SizedBox(height: t.spaceUnit),
          _Field(
            label: 'Bearer Token',
            controller: _tokenCtrl,
            hint: '（可空，与后端 config.yaml 一致）',
            obscure: true,
          ),
          SizedBox(height: t.spaceUnit * 1.5),
          Row(
            children: [
              GlassSurface(
                onTap: _save,
                radius: t.radiusXl,
                padding: EdgeInsets.symmetric(
                  horizontal: t.spaceUnit * 1.5,
                  vertical: t.spaceUnit * 0.8,
                ),
                child: Text('保存', style: TextStyle(color: t.primary, fontWeight: FontWeight.w700)),
              ),
              SizedBox(width: t.spaceUnit),
              GlassSurface(
                onTap: _checking ? null : _checkHealth,
                radius: t.radiusXl,
                padding: EdgeInsets.symmetric(
                  horizontal: t.spaceUnit * 1.5,
                  vertical: t.spaceUnit * 0.8,
                ),
                child: Text(
                  _checking ? '检查中…' : '测试连接',
                  style: TextStyle(color: t.textPrimary, fontWeight: FontWeight.w600),
                ),
              ),
              if (_healthResult != null) ...[
                SizedBox(width: t.spaceUnit),
                Expanded(
                  child: Text(
                    _healthResult!,
                    style: TextStyle(
                      color: _healthResult!.startsWith('在线') ? t.primary : t.accent,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    required this.hint,
    this.obscure = false,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final bool obscure;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: t.textSecondary, fontSize: 12)),
        SizedBox(height: t.spaceUnit * 0.4),
        GlassSurface(
          radius: t.radiusMd,
          padding: EdgeInsets.symmetric(horizontal: t.spaceUnit * 1.2),
          child: TextField(
            controller: controller,
            obscureText: obscure,
            style: TextStyle(color: t.textPrimary, fontSize: 14),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: hint,
              hintStyle: TextStyle(color: t.textSecondary, fontSize: 13),
              isCollapsed: true,
              contentPadding: EdgeInsets.symmetric(vertical: t.spaceUnit * 1.1),
            ),
          ),
        ),
      ],
    );
  }
}

// -- 数据 -----------------------------------------------------------------

class _DataCard extends ConsumerWidget {
  const _DataCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    return GlassSurface(
      radius: t.radiusLg,
      padding: EdgeInsets.all(t.spaceUnit * 1.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '库同步 / 行为日志',
            style: TextStyle(color: t.textPrimary, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: t.spaceUnit * 0.5),
          Text(
            '手动触发：把本机曲库元数据（不含 path）同步到后端，并上报缓存的行为日志。',
            style: TextStyle(color: t.textSecondary, fontSize: 12, height: 1.5),
          ),
          SizedBox(height: t.spaceUnit * 1.2),
          Row(
            children: [
              GlassSurface(
                onTap: () => _syncLibrary(context, ref),
                radius: t.radiusXl,
                padding: EdgeInsets.symmetric(
                  horizontal: t.spaceUnit * 1.5,
                  vertical: t.spaceUnit * 0.8,
                ),
                child: Text('同步曲库', style: TextStyle(color: t.primary, fontWeight: FontWeight.w700)),
              ),
              SizedBox(width: t.spaceUnit),
              GlassSurface(
                onTap: () => _uploadLogs(context, ref),
                radius: t.radiusXl,
                padding: EdgeInsets.symmetric(
                  horizontal: t.spaceUnit * 1.5,
                  vertical: t.spaceUnit * 0.8,
                ),
                child: Text('上报日志', style: TextStyle(color: t.textPrimary, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _syncLibrary(BuildContext context, WidgetRef ref) async {
    final t = Theme.of(context).tokens;
    try {
      final songs = await ref.read(songLibraryProvider.future);
      final accepted = await ref.read(agentClientProvider).syncLibrary(songs, const []);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已同步 ${songs.length} 首（后端接受 $accepted）',
              style: TextStyle(color: t.textPrimary)),
          backgroundColor: t.surface,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('同步失败：$e', style: TextStyle(color: t.textPrimary)),
          backgroundColor: t.surface,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _uploadLogs(BuildContext context, WidgetRef ref) async {
    final t = Theme.of(context).tokens;
    try {
      final repo = ref.read(playlistRepoProvider);
      final logs = await repo.recentBehaviorLogs(limit: 500);
      if (logs.isEmpty) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('无缓存日志', style: TextStyle(color: t.textPrimary)),
            backgroundColor: t.surface,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      final client = ref.read(agentClientProvider);
      final accepted = await client.logBehaviorBatch(logs);
      await repo.clearBehaviorLogs();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已上报 $accepted 条日志', style: TextStyle(color: t.textPrimary)),
          backgroundColor: t.surface,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('上报失败：$e', style: TextStyle(color: t.textPrimary)),
          backgroundColor: t.surface,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}
