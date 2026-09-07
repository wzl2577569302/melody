import 'package:flutter/material.dart';

import '../tokens.dart';
import 'glass_surface.dart';

/// PageBackButton —— 子页面统一返回按钮（玻璃风格圆形）。
///
/// 用于从"我的"页面 push 进入的子页面（曲库/歌单/搜索/设置等），
/// 解决 iOS 无系统返回键的问题。点击触发 `Navigator.maybePop`。
///
/// 样式：36×36 圆形玻璃 + 左箭头，与 Liquid Glass 主题一致。
class PageBackButton extends StatelessWidget {
  const PageBackButton({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return GlassSurface(
      onTap: onTap ?? () => Navigator.of(context).maybePop(),
      radius: 999,
      padding: EdgeInsets.all(t.spaceUnit * 0.7),
      child: Icon(
        Icons.arrow_back_ios_new_rounded,
        color: t.textPrimary,
        size: 18,
      ),
    );
  }
}

/// SubPageHeader —— 子页面统一标题栏（返回按钮 + 标题 + 可选右侧操作）。
///
/// 替换各子页面自定义的标题 Text，统一交互：左上角返回按钮（iOS 友好）。
class SubPageHeader extends StatelessWidget {
  const SubPageHeader({
    super.key,
    required this.title,
    this.action,
  });

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        t.spaceUnit * 1.5,
        t.spaceUnit * 1.5,
        t.spaceUnit * 2,
        t.spaceUnit,
      ),
      child: Row(
        children: [
          const PageBackButton(),
          SizedBox(width: t.spaceUnit * 1.2),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: t.textPrimary,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}
