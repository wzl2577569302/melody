import 'package:flutter/material.dart';

import '../tokens.dart';
import 'glass_surface.dart';

/// ListCard —— 列表行卡片（client-spec §5）。
///
/// 布局：封面缩略 + 标题 + 副标题 + 可选尾标。所有视觉值取自 [ThemeTokens]。
class ListCard extends StatelessWidget {
  const ListCard({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.coverUri,
    this.fallbackCoverInitial,
    this.onTap,
    this.padding,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final String? coverUri;
  final String? fallbackCoverInitial;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return GlassSurface(
      onTap: onTap,
      padding: padding ??
          EdgeInsets.symmetric(
            horizontal: t.spaceUnit * 1.5,
            vertical: t.spaceUnit,
          ),
      radius: t.radiusMd,
      child: Row(
        children: [
          _Cover(
            coverUri: coverUri,
            fallbackInitial: fallbackCoverInitial,
            size: t.spaceUnit * 5.5,
            radius: t.radiusSm,
          ),
          SizedBox(width: t.spaceUnit * 1.5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  SizedBox(height: t.spaceUnit * 0.3),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.textSecondary, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            SizedBox(width: t.spaceUnit),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// 缩略图：有 http(s) [coverUri] 用之，否则用首字母占位。颜色全部吃 token。
/// 本机封面（content:// / file://）由 on_audio_query 提供的 ThumbnailProvider
/// 在 data 层封装；MVP 阶段在卡片层只显示占位，避免跨平台 ImageProvider 风险。
class _Cover extends StatelessWidget {
  const _Cover({
    required this.coverUri,
    required this.fallbackInitial,
    required this.size,
    required this.radius,
  });

  final String? coverUri;
  final String? fallbackInitial;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    final initial =
        (fallbackInitial == null || fallbackInitial!.isEmpty) ? '♪' : fallbackInitial![0];

    Widget placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: t.primary.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Text(
        initial.toUpperCase(),
        style: TextStyle(
          color: t.primary,
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    final uri = coverUri;
    if (uri == null || uri.isEmpty) return placeholder;
    final isHttp = uri.startsWith('http://') || uri.startsWith('https://');
    if (!isHttp) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image(
        image: NetworkImage(uri),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => placeholder,
      ),
    );
  }
}
