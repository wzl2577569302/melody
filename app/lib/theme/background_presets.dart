import 'package:flutter/material.dart';

/// BackgroundPreset —— 预设背景定义。
///
/// 每个 preset 包含：
/// - [id]：唯一标识
/// - [label]：显示名
/// - [gradient]：多层渐变（用于渐变类背景）
/// - [imageUrl]：网络图片 URL（用于图片类背景，非空则覆盖 gradient）
@immutable
class BackgroundPreset {
  const BackgroundPreset({
    required this.id,
    required this.label,
    this.gradient,
    this.imageUrl,
  }) : assert(gradient != null || imageUrl != null,
            'preset must have either gradient or imageUrl');

  final String id;
  final String label;
  final List<Color>? gradient; // 渐变色组（从上到下）
  final String? imageUrl;
}

/// 内置预设背景表（与 HTML 模板对齐）
const List<BackgroundPreset> kBackgroundPresets = [
  BackgroundPreset(
    id: 'midnight',
    label: '午夜',
    gradient: [
      Color(0xFF05060A),
      Color(0xFF0E1018),
    ],
  ),
  BackgroundPreset(
    id: 'sunrise',
    label: '日出',
    gradient: [
      Color(0xFF2A1A3E),
      Color(0xFF1A1530),
    ],
  ),
  BackgroundPreset(
    id: 'forest',
    label: '森林',
    gradient: [
      Color(0xFF0A1F15),
      Color(0xFF051A10),
    ],
  ),
  BackgroundPreset(
    id: 'ocean',
    label: '海洋',
    gradient: [
      Color(0xFF051528),
      Color(0xFF020A18),
    ],
  ),
  // 注意：abstract/mountains 图片类背景需网络访问，暂用渐变兜底
  // 真正的图片背景由用户通过 settings 模块上传本地图片实现
];

/// 根据 id 查找预设
BackgroundPreset? findPreset(String id) {
  for (final p in kBackgroundPresets) {
    if (p.id == id) return p;
  }
  return null;
}
