import 'package:flutter/material.dart';

import 'tokens.dart';

/// LiquidGlassTokens —— 默认液态玻璃皮肤（client-spec §4）。
///
/// 对齐 Apple iOS 26 Liquid Glass 设计语言：
/// - 玻璃底色透白（非深色实底），让背景光晕渗出
/// - 较强 saturate（1.8）+ 微提亮 brightness（1.05）
/// - 边缘高光 α=0.35 模拟玻璃边缘折射
/// - 玻璃透明度大幅降低（0.08）让背景色彩主导视觉
const ThemeTokens liquidGlassTokens = ThemeTokens(
  background: Color(0xFF05060A),
  surface: Color(0xFF0E1018),
  surfaceGlass: Color(0xFFFFFFFF), // 透白底（Apple 风格，靠 opacity 控制透明度）
  primary: Color(0xFF7CC4FF),
  onPrimary: Color(0xFF04121F),
  textPrimary: Color(0xFFF2F4F8),
  textSecondary: Color(0xFF9AA3B2),
  divider: Color(0x14FFFFFF),
  accent: Color(0xFFB59BFF),
  glassBlur: 30,
  glassOpacity: 0.08, // 透白底 α=0.08，背景颜色能透出
  glassBorderOpacity: 0.10,
  glassSaturate: 1.8, // 背景透出颜色更鲜活
  glassBrightness: 1.05,
  glassHighlightOpacity: 0.35, // 边缘高光强度
  radiusSm: 8,
  radiusMd: 14,
  radiusLg: 20,
  radiusXl: 28,
  spaceUnit: 8,
  motionDurationMs: 280,
  motionCurve: 'easeOut',
  bgPreset: 'midnight',
  bgGradientColors: [
    Color(0xFF05060A),
    Color(0xFF0E1018),
  ],
);

/// 一套备选皮肤（用于设置模块切换演示，验证"UI 不写死"）。
/// 日间轻量玻璃风：浅底色 + 蓝紫主色。
const ThemeTokens daylightGlassTokens = ThemeTokens(
  background: Color(0xFFE9EEF6),
  surface: Color(0xFFF6F8FC),
  surfaceGlass: Color(0xFFFFFFFF),
  primary: Color(0xFF3D6BFF),
  onPrimary: Color(0xFFFFFFFF),
  textPrimary: Color(0xFF101722),
  textSecondary: Color(0xFF5A6577),
  divider: Color(0x22000000),
  accent: Color(0xFF7A5BFF),
  glassBlur: 18,
  glassOpacity: 0.6,
  glassBorderOpacity: 0.22,
  glassSaturate: 1.4,
  glassBrightness: 1.02,
  glassHighlightOpacity: 0.5,
  radiusSm: 10,
  radiusMd: 16,
  radiusLg: 22,
  radiusXl: 30,
  spaceUnit: 8,
  motionDurationMs: 240,
  motionCurve: 'easeOutCubic',
  bgPreset: 'daylight',
  bgGradientColors: [
    Color(0xFFE9EEF6),
    Color(0xFFF6F8FC),
  ],
);
