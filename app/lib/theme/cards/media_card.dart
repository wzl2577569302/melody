import 'package:flutter/material.dart';

import '../tokens.dart';
import 'glass_surface.dart';

/// MediaCard —— 媒体卡（client-spec §5）。
///
/// 用于专辑 / 艺人 / 歌单网格：大封面 + 标题 + 副标题。所有视觉值吃 token。
class MediaCard extends StatelessWidget {
  const MediaCard({
    super.key,
    required this.title,
    this.subtitle,
    this.coverUri,
    this.fallbackCoverInitial,
    this.onTap,
    this.aspectRatio = 1.0,
  });

  final String title;
  final String? subtitle;
  final String? coverUri;
  final String? fallbackCoverInitial;
  final VoidCallback? onTap;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return GlassSurface(
      onTap: onTap,
      padding: EdgeInsets.all(t.spaceUnit * 1.25),
      radius: t.radiusLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: aspectRatio,
            child: _Cover(
              coverUri: coverUri,
              fallbackInitial: fallbackCoverInitial,
              radius: t.radiusMd,
            ),
          ),
          SizedBox(height: t.spaceUnit * 1.2),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: t.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null) ...[
            SizedBox(height: t.spaceUnit * 0.25),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: t.textSecondary, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({
    required this.coverUri,
    required this.fallbackInitial,
    required this.radius,
  });

  final String? coverUri;
  final String? fallbackInitial;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    final initial = (fallbackInitial == null || fallbackInitial!.isEmpty)
        ? '♪'
        : fallbackInitial![0];

    final placeholder = Container(
      decoration: BoxDecoration(
        color: t.accent.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Text(
        initial.toUpperCase(),
        style: TextStyle(
          color: t.accent,
          fontSize: 32,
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
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => placeholder,
      ),
    );
  }
}
