import 'dart:async';

/// EventBus —— 模块间事件总线（client-spec §2 / §3）。
///
/// 模块间**只**通过本总线通信，禁止互相 import 硬编码。
/// 实现简单：单 [StreamController.broadcast]，按事件类型分发。
///
/// 使用：
/// ```dart
/// bus.fire(PlaySongEvent(songId));
/// bus.on<PlaySongEvent>().listen((e) { ... });
/// ```
class EventBus {
  EventBus() : _controller = StreamController<AppEvent>.broadcast();

  final StreamController<AppEvent> _controller;

  Stream<AppEvent> get stream => _controller.stream;

  void fire(AppEvent event) => _controller.add(event);

  Stream<T> on<T extends AppEvent>() =>
      _controller.stream.where((e) => e is T).cast<T>();

  Future<void> dispose() => _controller.close();
}

/// 所有事件基类。
abstract class AppEvent {
  const AppEvent();
}

/// 播放单首歌（可带上下文 source，便于行为日志）。
class PlaySongEvent extends AppEvent {
  const PlaySongEvent(this.songId, {this.source});
  final String songId;
  final String? source; // 'library' / 'playlist:abc' / 'ai_butler' / ...
}

/// 播放一个队列（替换当前队列）。
class PlayQueueEvent extends AppEvent {
  const PlayQueueEvent(this.songIds, {this.startIndex = 0, this.source});
  final List<String> songIds;
  final int startIndex;
  final String? source;
}

class TogglePlayEvent extends AppEvent {
  const TogglePlayEvent();
}

class NextEvent extends AppEvent {
  const NextEvent();
}

class PreviousEvent extends AppEvent {
  const PreviousEvent();
}

class SeekEvent extends AppEvent {
  const SeekEvent(this.positionMs);
  final int positionMs;
}

/// 把当前播放歌曲加入收藏 / 取消收藏。
class FavoriteToggleEvent extends AppEvent {
  const FavoriteToggleEvent(this.songId, {required this.favorite});
  final String songId;
  final bool favorite;
}

/// 把若干歌曲加入指定歌单（playlistId 为 null 时弹"选择歌单"）。
class AddToPlaylistEvent extends AppEvent {
  const AddToPlaylistEvent(this.songIds, {this.playlistId});
  final List<String> songIds;
  final String? playlistId;
}

/// 打开 AI 管家并预填文本（任意模块可触发，如"搜到这首歌 → 问 AI 类似推荐"）。
class OpenAIChatEvent extends AppEvent {
  const OpenAIChatEvent(this.text);
  final String text;
}

/// 主题/皮肤切换事件（settings 模块发出，app 监听重建）。
class ThemeChangedEvent extends AppEvent {
  const ThemeChangedEvent(this.skinId);
  final String skinId;
}

/// 行为日志事件（player 触发，由 ai 模块订阅上报后端）。
class BehaviorLogEvent extends AppEvent {
  const BehaviorLogEvent(this.log);
  final BehaviorLogPayload log;
}

/// 行为日志载荷，对应 shared-contracts §1 的 BehaviorLog。
/// （事件总线上传递的纯数据；上传时由 [AgentClient] 序列化。）
class BehaviorLogPayload {
  const BehaviorLogPayload({
    required this.id,
    required this.songId,
    required this.action,
    required this.positionMs,
    required this.ts,
    this.source,
    this.hourOfDay,
    this.isShuffle,
  });

  final String id;
  final String songId;
  final String action; // play|pause|skip|complete|fav|unfav
  final int positionMs;
  final int ts;
  final String? source;
  final int? hourOfDay;
  final bool? isShuffle;

  Map<String, dynamic> toJson() => {
        'id': id,
        'songId': songId,
        'action': action,
        'positionMs': positionMs,
        'ts': ts,
        if (source != null || hourOfDay != null || isShuffle != null)
          'context': {
            if (source != null) 'source': source,
            if (hourOfDay != null) 'hourOfDay': hourOfDay,
            if (isShuffle != null) 'isShuffle': isShuffle,
          },
      };
}
