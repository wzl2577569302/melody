import 'package:flutter/material.dart';

/// ThemeTokens —— 主题令牌集合（client-spec §4）。
///
/// 所有 UI 组件只能消费本类的字段，禁止硬编码颜色/圆角/模糊值。
/// 默认实现见 [LiquidGlassTokens]；可由 [ThemeLoader] 从 JSON 加载自定义皮肤。
@immutable
class ThemeTokens extends ThemeExtension<ThemeTokens> {
  const ThemeTokens({
    required this.background,
    required this.surface,
    required this.surfaceGlass,
    required this.primary,
    required this.onPrimary,
    required this.textPrimary,
    required this.textSecondary,
    required this.divider,
    required this.accent,
    required this.glassBlur,
    required this.glassOpacity,
    required this.glassBorderOpacity,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusXl,
    required this.spaceUnit,
    required this.motionDurationMs,
    required this.motionCurve,
    this.glassSaturate = 1.8,
    this.glassBrightness = 1.05,
    this.glassHighlightOpacity = 0.35,
    this.bgPreset = 'midnight',
    this.bgImageUrl,
    this.bgGradientColors = const [
      Color(0xFF05060A),
      Color(0xFF0E1018),
    ],
  });

  final Color background;
  final Color surface;
  final Color surfaceGlass; // 玻璃面底色（半透明）
  final Color primary;
  final Color onPrimary;
  final Color textPrimary;
  final Color textSecondary;
  final Color divider;
  final Color accent;

  final double glassBlur; // 模糊强度
  final double glassOpacity;
  final double glassBorderOpacity;

  /// Liquid Glass 增强（对齐 Apple iOS 26 风格）
  /// saturate + brightness 通过 ColorFilter.matrix 叠加在 BackdropFilter 之上
  final double glassSaturate; // 饱和度倍率（1.0 = 不变，1.8 = 鲜艳）
  final double glassBrightness; // 亮度倍率（1.05 = 微提亮）
  final double glassHighlightOpacity; // 边缘高光强度（顶部内阴影 alpha）

  /// 可自定义背景
  /// - [bgPreset]：预设背景 id（midnight/sunrise/forest/ocean/abstract/mountains）
  /// - [bgImageUrl]：自定义背景图 URL（非空则覆盖 preset）
  /// - [bgGradientColors]：渐变背景色组（preset=midnight 等渐变类用）
  final String bgPreset;
  final String? bgImageUrl;
  final List<Color> bgGradientColors;

  final double radiusSm, radiusMd, radiusLg, radiusXl;
  final double spaceUnit; // 间距基准

  final int motionDurationMs;
  final String motionCurve; // 如 "easeOut"

  /// 解析 [motionCurve] 名称到 [Curve]。
  Curve get resolvedCurve {
    switch (motionCurve) {
      case 'easeIn':
        return Curves.easeIn;
      case 'easeInOut':
        return Curves.easeInOut;
      case 'easeOutCubic':
        return Curves.easeOutCubic;
      case 'fastOutSlowIn':
        return Curves.fastOutSlowIn;
      case 'linear':
        return Curves.linear;
      case 'easeOut':
      default:
        return Curves.easeOut;
    }
  }

  Duration get motionDuration => Duration(milliseconds: motionDurationMs);

  /// 从 JSON 构造（用于 [ThemeLoader] 加载自定义皮肤）。
  /// 颜色字段接受 `#RRGGBB` / `#AARRGGBB` 字符串。
  factory ThemeTokens.fromJson(Map<String, dynamic> json) {
    Color parseColor(String key, Color fallback) {
      final v = json[key];
      if (v is String) {
        final hex = v.replaceFirst('#', '');
        if (hex.length == 6) {
          return Color(int.parse('FF$hex', radix: 16));
        }
        if (hex.length == 8) {
          return Color(int.parse(hex, radix: 16));
        }
      }
      return fallback;
    }

    double parseDouble(String key, double fallback) {
      final v = json[key];
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v) ?? fallback;
      return fallback;
    }

    int parseInt(String key, int fallback) {
      final v = json[key];
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? fallback;
      return fallback;
    }

    String parseString(String key, String fallback) {
      final v = json[key];
      if (v is String) return v;
      return fallback;
    }

    return ThemeTokens(
      background: parseColor('background', const Color(0xFF05060A)),
      surface: parseColor('surface', const Color(0xFF0E1018)),
      surfaceGlass: parseColor('surfaceGlass', const Color(0x66FFFFFF)),
      primary: parseColor('primary', const Color(0xFF7CC4FF)),
      onPrimary: parseColor('onPrimary', const Color(0xFF04121F)),
      textPrimary: parseColor('textPrimary', const Color(0xFFF2F4F8)),
      textSecondary: parseColor('textSecondary', const Color(0xFF9AA3B2)),
      divider: parseColor('divider', const Color(0x22FFFFFF)),
      accent: parseColor('accent', const Color(0xFFB59BFF)),
      glassBlur: parseDouble('glassBlur', 24),
      glassOpacity: parseDouble('glassOpacity', 0.08),
      glassBorderOpacity: parseDouble('glassBorderOpacity', 0.10),
      glassSaturate: parseDouble('glassSaturate', 1.8),
      glassBrightness: parseDouble('glassBrightness', 1.05),
      glassHighlightOpacity: parseDouble('glassHighlightOpacity', 0.35),
      radiusSm: parseDouble('radiusSm', 8),
      radiusMd: parseDouble('radiusMd', 14),
      radiusLg: parseDouble('radiusLg', 20),
      radiusXl: parseDouble('radiusXl', 28),
      spaceUnit: parseDouble('spaceUnit', 8),
      motionDurationMs: parseInt('motionDurationMs', 280),
      motionCurve: parseString('motionCurve', 'easeOut'),
      bgPreset: parseString('bgPreset', 'midnight'),
      bgImageUrl: json['bgImageUrl'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'background': '#${background.toARGB32().toRadixString(16).padLeft(8, '0')}',
        'surface': '#${surface.toARGB32().toRadixString(16).padLeft(8, '0')}',
        'surfaceGlass': '#${surfaceGlass.toARGB32().toRadixString(16).padLeft(8, '0')}',
        'primary': '#${primary.toARGB32().toRadixString(16).padLeft(8, '0')}',
        'onPrimary': '#${onPrimary.toARGB32().toRadixString(16).padLeft(8, '0')}',
        'textPrimary': '#${textPrimary.toARGB32().toRadixString(16).padLeft(8, '0')}',
        'textSecondary': '#${textSecondary.toARGB32().toRadixString(16).padLeft(8, '0')}',
        'divider': '#${divider.toARGB32().toRadixString(16).padLeft(8, '0')}',
        'accent': '#${accent.toARGB32().toRadixString(16).padLeft(8, '0')}',
        'glassBlur': glassBlur,
        'glassOpacity': glassOpacity,
        'glassBorderOpacity': glassBorderOpacity,
        'glassSaturate': glassSaturate,
        'glassBrightness': glassBrightness,
        'glassHighlightOpacity': glassHighlightOpacity,
        'radiusSm': radiusSm,
        'radiusMd': radiusMd,
        'radiusLg': radiusLg,
        'radiusXl': radiusXl,
        'spaceUnit': spaceUnit,
        'motionDurationMs': motionDurationMs,
        'motionCurve': motionCurve,
        'bgPreset': bgPreset,
        if (bgImageUrl != null) 'bgImageUrl': bgImageUrl,
      };

  @override
  ThemeTokens copyWith({
    Color? background,
    Color? surface,
    Color? surfaceGlass,
    Color? primary,
    Color? onPrimary,
    Color? textPrimary,
    Color? textSecondary,
    Color? divider,
    Color? accent,
    double? glassBlur,
    double? glassOpacity,
    double? glassBorderOpacity,
    double? glassSaturate,
    double? glassBrightness,
    double? glassHighlightOpacity,
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusXl,
    double? spaceUnit,
    int? motionDurationMs,
    String? motionCurve,
    String? bgPreset,
    String? bgImageUrl,
    List<Color>? bgGradientColors,
  }) {
    return ThemeTokens(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceGlass: surfaceGlass ?? this.surfaceGlass,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      divider: divider ?? this.divider,
      accent: accent ?? this.accent,
      glassBlur: glassBlur ?? this.glassBlur,
      glassOpacity: glassOpacity ?? this.glassOpacity,
      glassBorderOpacity: glassBorderOpacity ?? this.glassBorderOpacity,
      glassSaturate: glassSaturate ?? this.glassSaturate,
      glassBrightness: glassBrightness ?? this.glassBrightness,
      glassHighlightOpacity: glassHighlightOpacity ?? this.glassHighlightOpacity,
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      radiusXl: radiusXl ?? this.radiusXl,
      spaceUnit: spaceUnit ?? this.spaceUnit,
      motionDurationMs: motionDurationMs ?? this.motionDurationMs,
      motionCurve: motionCurve ?? this.motionCurve,
      bgPreset: bgPreset ?? this.bgPreset,
      bgImageUrl: bgImageUrl ?? this.bgImageUrl,
      bgGradientColors: bgGradientColors ?? this.bgGradientColors,
    );
  }

  @override
  ThemeTokens lerp(ThemeExtension<ThemeTokens>? other, double t) {
    if (other is! ThemeTokens) return this;
    return ThemeTokens(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceGlass: Color.lerp(surfaceGlass, other.surfaceGlass, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      glassBlur: _lerp(glassBlur, other.glassBlur, t),
      glassOpacity: _lerp(glassOpacity, other.glassOpacity, t),
      glassBorderOpacity: _lerp(glassBorderOpacity, other.glassBorderOpacity, t),
      glassSaturate: _lerp(glassSaturate, other.glassSaturate, t),
      glassBrightness: _lerp(glassBrightness, other.glassBrightness, t),
      glassHighlightOpacity: _lerp(glassHighlightOpacity, other.glassHighlightOpacity, t),
      radiusSm: _lerp(radiusSm, other.radiusSm, t),
      radiusMd: _lerp(radiusMd, other.radiusMd, t),
      radiusLg: _lerp(radiusLg, other.radiusLg, t),
      radiusXl: _lerp(radiusXl, other.radiusXl, t),
      spaceUnit: _lerp(spaceUnit, other.spaceUnit, t),
      motionDurationMs:
          _lerp(motionDurationMs.toDouble(), other.motionDurationMs.toDouble(), t).round(),
      motionCurve: t < 0.5 ? motionCurve : other.motionCurve,
      bgPreset: t < 0.5 ? bgPreset : other.bgPreset,
      bgImageUrl: t < 0.5 ? bgImageUrl : other.bgImageUrl,
      bgGradientColors: t < 0.5 ? bgGradientColors : other.bgGradientColors,
    );
  }
}

// 私有，避免与 dart:ui 的顶层 lerpDouble 同名冲突。
double _lerp(double a, double b, double t) => a + (b - a) * t;

/// 便捷扩展：从 [Theme] 取 [ThemeTokens]。
extension ThemeTokensExtension on ThemeData {
  ThemeTokens get tokens => extension<ThemeTokens>()!;
}
