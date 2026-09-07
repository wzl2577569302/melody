import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:yaml/yaml.dart';

import 'event_bus.dart';

/// WidgetBuilder 简写（spec §2）。
typedef WidgetBuilder = Widget Function(BuildContext context);

/// 模块定义（client-spec §2）。
///
/// 模块自身**不持有顺序/启用状态**——顺序与启用由 `module_config.yaml` 决定。
@immutable
class ModuleDefinition {
  const ModuleDefinition({
    required this.id,
    required this.title,
    required this.iconToken,
    required this.pageBuilder,
    this.selectedIconToken,
    this.onRegister,
  });

  final String id; // 唯一，如 "library"
  final String title; // 显示名
  final String iconToken; // 主题层解析为图标，不写死 IconData
  final String? selectedIconToken; // 选中态图标 token（缺省回退到 iconToken）
  final WidgetBuilder pageBuilder; // 该模块的页面
  final void Function(ModuleContext ctx)? onRegister; // 注册服务/事件监听（可选）
}

/// 模块契约（spec §2）。
abstract class ModuleContract {
  ModuleDefinition definition();
}

/// 传给 [ModuleDefinition.onRegister] 的上下文，提供总线等基础设施。
class ModuleContext {
  ModuleContext(this.eventBus);
  final EventBus eventBus;
}

/// `module_config.yaml` 中单个模块的配置项。
@immutable
class ModuleConfigEntry {
  const ModuleConfigEntry({required this.id, required this.enabled, required this.order});
  final String id;
  final bool enabled;
  final int order;
}

/// 模块注册表（client-spec §3）。
///
/// 职责：
/// - 接收 [registerAllModules] 注册的全部 [ModuleDefinition]。
/// - 加载 `module_config.yaml`，按 enabled/order 过滤排序。
/// - 暴露最终用于生成底部 Tab 的 [enabledModules]。
/// - 对启用模块回调 onRegister（注册事件监听）；禁用模块不回调、不实例化为页面。
///
/// **禁止**在此处或 app.dart 中硬编码 tab 列表。
class ModuleRegistry {
  ModuleRegistry();

  final Map<String, ModuleDefinition> _defs = {};

  void register(ModuleDefinition def) {
    if (_defs.containsKey(def.id)) {
      debugPrint('ModuleRegistry: duplicate module id "${def.id}" ignored.');
      return;
    }
    _defs[def.id] = def;
  }

  /// 取已注册的全部定义（顺序未定）。
  Iterable<ModuleDefinition> get all => _defs.values;

  /// 取单个定义（用于禁用模块的页面查询等）。
  ModuleDefinition? byId(String id) => _defs[id];

  /// 加载配置并返回启用且按 order 排序的 [ModuleDefinition] 列表。
  /// 同时对启用模块调用 onRegister。
  ///
  /// [configAssetPath] 为 `assets/` 下的 yaml 路径，默认 `assets/module_config.yaml`。
  Future<List<ModuleDefinition>> loadEnabled({
    String configAssetPath = 'assets/module_config.yaml',
    required ModuleContext ctx,
  }) async {
    final entries = await _loadConfig(configAssetPath);
    final enabledMap = <String, ModuleConfigEntry>{};
    for (final e in entries) {
      enabledMap[e.id] = e;
    }

    final list = <ModuleDefinition>[];
    for (final def in _defs.values) {
      final cfg = enabledMap[def.id];
      // 配置缺失或 enabled != true → 视为禁用，跳过
      if (cfg == null || !cfg.enabled) continue;
      list.add(def);
    }
    // 按 order 升序排序
    list.sort((a, b) {
      final oa = enabledMap[a.id]!.order;
      final ob = enabledMap[b.id]!.order;
      return oa.compareTo(ob);
    });

    // 仅对启用模块回调 onRegister（注册事件监听等服务）
    for (final def in list) {
      def.onRegister?.call(ctx);
    }
    return list;
  }

  Future<List<ModuleConfigEntry>> _loadConfig(String assetPath) async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      final doc = loadYaml(raw) as YamlMap;
      final modules = doc['modules'];
      if (modules is! YamlList) return const [];
      final out = <ModuleConfigEntry>[];
      for (final m in modules) {
        if (m is YamlMap) {
          final id = m['id']?.toString();
          if (id == null) continue;
          out.add(ModuleConfigEntry(
            id: id,
            enabled: m['enabled']?.toString() != 'false',
            order: (m['order'] is num) ? (m['order'] as num).toInt() : 999,
          ));
        }
      }
      return out;
    } catch (e) {
      debugPrint('ModuleRegistry._loadConfig($assetPath) failed: $e\n'
          'Falling back to all-enabled default order by registration.');
      // 兜底：启用全部已注册模块，按注册顺序赋 order。
      // 避免配置加载失败时所有模块被禁用（白屏无 Tab）。
      var order = 0;
      return _defs.values
          .map((def) => ModuleConfigEntry(
                id: def.id,
                enabled: true,
                order: order++,
              ))
          .toList();
    }
  }
}
