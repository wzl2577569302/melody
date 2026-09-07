import '../models.dart';

/// PlaylistImporter —— 外部歌单链接解析接口预留（client-spec §7）。
///
/// MVP 阶段**不实现**；阶段2 接入链接解析（如网易云/QQ 音乐分享链接）时，
/// 在此实现 `importFromUrl` 把外部歌单转成 [Playlist]（仅元数据 + songId 占位，
/// 不下载音频，遵守合规红线）。
abstract class PlaylistImporter {
  /// 解析外部链接，返回一个待确认的 [Playlist]（songIds 可能为本机匹配到的曲目）。
  /// UI 须弹确认后落盘。
  Future<Playlist?> importFromUrl(String url);

  /// 该 importer 支持的 host/前缀，用于在 UI 显示图标。
  String get displayName;
}

/// StubImporter —— MVP 占位实现，永远返回 null。
class StubImporter implements PlaylistImporter {
  const StubImporter();
  @override
  String get displayName => 'Stub (阶段2)';

  @override
  Future<Playlist?> importFromUrl(String url) async {
    // 阶段2 实现：解析 URL → 拉取歌单元数据 → 匹配本机曲目 → 返回 Playlist
    return null;
  }
}
