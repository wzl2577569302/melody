import 'package:flutter/material.dart';

/// 把 [iconToken]（字符串）解析为 [IconData]。
///
/// token 化的图标层（client-spec §2：iconToken 不写死 IconData）。
/// 默认解析 Material Icons；皮肤若想换图标库可在主题层扩展此映射。
IconData resolveIconToken(String token) {
  return _iconMap[token] ?? Icons.widgets_outlined;
}

const Map<String, IconData> _iconMap = <String, IconData>{
  // 模块图标
  'mine': Icons.person_outline_rounded,
  'mine_filled': Icons.person_rounded,
  'library': Icons.library_music_outlined,
  'library_filled': Icons.library_music,
  'player': Icons.play_circle_outline,
  'player_filled': Icons.play_circle,
  'playlist': Icons.queue_music_outlined,
  'playlist_filled': Icons.queue_music,
  'search': Icons.search_outlined,
  'search_filled': Icons.search,
  'ai_butler': Icons.auto_awesome_outlined,
  'ai_butler_filled': Icons.auto_awesome,
  'settings': Icons.settings_outlined,
  'settings_filled': Icons.settings,

  // 通用图标
  'play': Icons.play_arrow_rounded,
  'pause': Icons.pause_rounded,
  'next': Icons.skip_next_rounded,
  'previous': Icons.skip_previous_rounded,
  'shuffle': Icons.shuffle_rounded,
  'repeat': Icons.repeat_rounded,
  'repeat_one': Icons.repeat_one_rounded,
  'favorite': Icons.favorite_rounded,
  'favorite_outline': Icons.favorite_outline,
  'more': Icons.more_horiz_rounded,
  'close': Icons.close_rounded,
  'back': Icons.arrow_back_rounded,
  'send': Icons.send_rounded,
  'add': Icons.add_rounded,
  'check': Icons.check_rounded,
  'music': Icons.music_note_rounded,
  'album': Icons.album_outlined,
  'artist': Icons.person_outline_rounded,
  'folder': Icons.folder_outlined,
  'theme': Icons.palette_outlined,
};
