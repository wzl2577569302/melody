import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart';

import 'liquid_glass.dart';
import 'tokens.dart';

/// ThemeLoader —— 皮肤加载器（client-spec §4）。
///
/// 职责：
/// - 提供默认皮肤（[liquidGlassTokens]）。
/// - 支持从 JSON 字符串 / assets 路径 / 内存预设 加载自定义皮肤。
/// - 支持运行时切换皮肤（由 settings 模块调用）。
///
/// 注：本类是无状态工具类；当前活跃皮肤由 [ThemeProvider]（riverpod
/// Notifier）持有，本类只负责"产出 ThemeTokens"。
class ThemeLoader {
  ThemeLoader._();

  /// 内置皮肤表（id → tokens）。settings 模块按 id 切换。
  static const Map<String, ThemeTokens> builtinSkins = {
    'liquid_glass': liquidGlassTokens,
    'daylight_glass': daylightGlassTokens,
  };

  /// 默认皮肤 id。
  static const String defaultSkinId = 'liquid_glass';

  /// 取内置皮肤；不存在则回退默认。
  static ThemeTokens builtin(String id) =>
      builtinSkins[id] ?? liquidGlassTokens;

  /// 从 JSON 字符串加载皮肤。
  static ThemeTokens fromJsonString(String json) {
    final decoded = jsonDecode(json);
    if (decoded is Map<String, dynamic>) {
      return ThemeTokens.fromJson(decoded);
    }
    return liquidGlassTokens;
  }

  /// 从 assets 路径加载皮肤 JSON。
  static Future<ThemeTokens> fromAsset(String assetPath) async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      return fromJsonString(raw);
    } catch (e) {
      debugPrint('ThemeLoader.fromAsset($assetPath) failed: $e');
      return liquidGlassTokens;
    }
  }
}
