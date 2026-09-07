import 'dart:ui';

import 'package:flutter/material.dart';

import '../tokens.dart';

/// GlassSurface —— 玻璃容器底层原语（client-spec §5）。
///
/// 所有卡片（ListCard / MediaCard / RecommendCard / ChatCard）必须基于本组件。
/// 实现要点（对齐 Apple iOS 26 Liquid Glass 风格）：
/// 1. [BackdropFilter] 高斯模糊 + [ColorFilter.matrix] 提升 saturate/brightness
///    —— 让背景颜色透出更鲜活、不灰蒙。
/// 2. 半透明白底（[ThemeTokens.surfaceGlass] × [ThemeTokens.glassOpacity]）——
///    Apple 风格用透白而非深色实底，让背景光晕渗出。
/// 3. **边缘高光**：顶部 1px 内阴影（白色 α=0.35）+ 四向 subtle 内阴影，
///    模拟玻璃边缘的光线折射——这是 Liquid Glass 的灵魂。
/// 4. 双层外阴影（8px+2px）营造悬浮感。
///
/// **禁止**硬编码颜色/圆角/模糊值，全部走 [ThemeTokens]。
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius,
    this.blur,
    this.opacity,
    this.borderOpacity,
    this.border,
    this.elevation,
    this.onTap,
    this.alignment,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? radius;
  final double? blur;
  final double? opacity;
  final double? borderOpacity;
  final Border? border;
  final double? elevation;
  final VoidCallback? onTap;
  final AlignmentGeometry? alignment;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    final r = radius ?? t.radiusLg;
    final b = blur ?? t.glassBlur;
    final op = opacity ?? t.glassOpacity;
    final bop = borderOpacity ?? t.glassBorderOpacity;
    final highlight = t.glassHighlightOpacity;

    // 边缘高光：顶部强高光 + 底部/左右 subtle 高光（模拟玻璃边缘折射）
    final innerShadows = <BoxShadow>[
      BoxShadow(
        color: Colors.white.withValues(alpha: highlight),
        blurRadius: 1,
        spreadRadius: 0,
        offset: const Offset(0, 1),
      ),
      BoxShadow(
        color: Colors.white.withValues(alpha: highlight * 0.15),
        blurRadius: 1,
        spreadRadius: 0,
        offset: const Offset(0, -1),
      ),
      BoxShadow(
        color: Colors.white.withValues(alpha: highlight * 0.2),
        blurRadius: 1,
        spreadRadius: 0,
        offset: const Offset(-1, 0),
      ),
      BoxShadow(
        color: Colors.white.withValues(alpha: highlight * 0.2),
        blurRadius: 1,
        spreadRadius: 0,
        offset: const Offset(1, 0),
      ),
    ];

    // 双层外阴影营造悬浮感
    final outerShadows = elevation == null
        ? <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 32,
              spreadRadius: 0,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 8,
              spreadRadius: 0,
              offset: const Offset(0, 2),
            ),
          ]
        : <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: elevation!,
              spreadRadius: 0,
              offset: const Offset(0, 4),
            ),
          ];

    // 1. 底层：半透明白底 + 边框 + 内外阴影
    final container = DecoratedBox(
      decoration: BoxDecoration(
        color: t.surfaceGlass.withValues(alpha: op),
        borderRadius: BorderRadius.circular(r),
        border: border ??
            Border.all(
              color: Colors.white.withValues(alpha: bop),
              width: 0.8,
            ),
        boxShadow: [...innerShadows, ...outerShadows],
      ),
      child: Padding(
        padding: padding ?? EdgeInsets.zero,
        child: alignment == null ? child : Align(alignment: alignment!, child: child),
      ),
    );

    // 2. 中层：BackdropFilter 模糊 + ColorFilter 提升 saturate/brightness
    //    ColorFilter.matrix 在 BackdropFilter 之后应用，处理"透过玻璃看到的"像素
    //    saturate matrix 参考 W3C 标准：
    //    |0.213+0.787s  0.715-0.715s  0.072-0.072s  0  0|
    //    |0.213-0.213s  0.715+0.285s  0.072-0.072s  0  0|
    //    |0.213-0.213s  0.715-0.715s  0.072+0.928s  0  0|
    //    |0            0             0              1  0|
    final s = t.glassSaturate;
    final br = t.glassBrightness;
    final sR = 0.213 + 0.787 * s;
    final sG = 0.715 - 0.715 * s;
    final sB = 0.072 - 0.072 * s;
    final sG2 = 0.715 + 0.285 * s;
    final sB2 = 0.072 + 0.928 * s;
    final saturateMatrix = ColorFilter.matrix(<double>[
      sR * br, sG * br, sB * br, 0, 0, //
      sR * br * 0.85, sG2 * br, sB * br, 0, 0, //
      sR * br, sG * br, sB2 * br, 0, 0, //
      0, 0, 0, 1, 0, //
    ]);

    Widget layered = ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: BackdropFilter(
        filter: ImageFilter.compose(
          outer: ImageFilter.blur(sigmaX: b, sigmaY: b),
          inner: saturateMatrix,
        ),
        child: container,
      ),
    );

    // 3. 外层 margin + 点击
    if (margin != null) {
      layered = Padding(padding: margin!, child: layered);
    }
    if (onTap != null) {
      layered = GestureDetector(onTap: onTap, child: layered);
    }
    return layered;
  }
}
