import 'package:flutter/material.dart';

import '../tokens.dart';
import 'glass_surface.dart';
import 'recommend_card.dart';

/// ChatCard —— 对话气泡（client-spec §5）。
///
/// 支持 user / assistant 两侧气泡；assistant 气泡内可内嵌 [RecommendCard]
/// （来自 agent 的 `card` 事件）。所有视觉值吃 token。
class ChatCard extends StatelessWidget {
  const ChatCard({
    super.key,
    required this.role,
    required this.text,
    this.cards = const <RecommendCard>[],
    this.streaming = false,
  });

  /// 'user' / 'assistant' / 'system'
  final String role;
  final String text;
  final List<RecommendCard> cards;
  final bool streaming;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    final isUser = role == 'user';
    final align = isUser ? Alignment.centerRight : Alignment.centerLeft;

    return Align(
      alignment: align,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        child: Column(
          crossAxisAlignment:
              isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            GlassSurface(
              radius: t.radiusLg,
              padding: EdgeInsets.symmetric(
                horizontal: t.spaceUnit * 1.5,
                vertical: t.spaceUnit * 1.1,
              ),
              opacity: isUser ? t.glassOpacity + 0.1 : t.glassOpacity,
              child: Column(
                crossAxisAlignment: isUser
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SelectableText(
                    text + (streaming ? '▍' : ''),
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            for (final c in cards) ...[
              SizedBox(height: t.spaceUnit),
              c,
            ],
          ],
        ),
      ),
    );
  }
}
