import 'package:flutter/material.dart';

import '../tokens.dart';
import 'glass_surface.dart';

/// RecommendCard —— 推荐卡（client-spec §5 / shared-contracts §3）。
///
/// 渲染 agent `/api/chat` 返回的 `card` 事件：
/// 封面占位 + 标题 + **理由文本** + 播放按钮。所有视觉值吃 token。
class RecommendCard extends StatelessWidget {
  const RecommendCard({
    super.key,
    required this.title,
    required this.reason,
    this.songIds = const <String>[],
    this.coverUri,
    this.onPlay,
    this.metadata,
  });

  final String title;
  final String reason;
  final List<String> songIds;
  final String? coverUri;
  final VoidCallback? onPlay;

  /// 透传 agent card 事件的额外字段（如 kind），便于上层调试/埋点。
  final Map<String, dynamic>? metadata;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return GlassSurface(
      padding: EdgeInsets.all(t.spaceUnit * 1.5),
      radius: t.radiusLg,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: t.spaceUnit * 7,
            height: t.spaceUnit * 7,
            decoration: BoxDecoration(
              color: t.accent.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(t.radiusMd),
            ),
            alignment: Alignment.center,
            child: Icon(Icons.auto_awesome, color: t.accent, size: t.spaceUnit * 3.5),
          ),
          SizedBox(width: t.spaceUnit * 1.5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: t.spaceUnit * 0.4),
                Text(
                  reason,
                  style: TextStyle(color: t.textSecondary, fontSize: 13, height: 1.4),
                ),
                if (songIds.isNotEmpty) ...[
                  SizedBox(height: t.spaceUnit * 0.4),
                  Text(
                    '${songIds.length} 首',
                    style: TextStyle(color: t.primary, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          if (onPlay != null) ...[
            SizedBox(width: t.spaceUnit),
            _PlayButton(onPressed: onPlay),
          ],
        ],
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return Material(
      color: t.primary,
      borderRadius: BorderRadius.circular(t.radiusXl),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(t.radiusXl),
        child: Padding(
          padding: EdgeInsets.all(t.spaceUnit * 1.4),
          child: Icon(Icons.play_arrow_rounded, color: t.onPrimary, size: 22),
        ),
      ),
    );
  }
}
