import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../core/event_bus.dart';
import '../data/models.dart';

/// 播放模式（client-spec §6）。
enum PlayMode {
  sequence, // 顺序播放（列表末尾停止）
  shuffle, // 随机播放
  repeatOne, // 单曲循环
}

/// AudioPlayerService —— just_audio + audio_service 统一封装（client-spec §6）。
///
/// 职责：
/// - 队列管理（当前队列、上下首、清空）
/// - 播放模式（顺序/随机/单曲循环）
/// - 进度拖拽 + 断点续播（记忆每首 position + 全局"继续上次"）
/// - 后台播放 + 通知栏 + 锁屏 + 蓝牙线控（由 [MelodyAudioHandler] 经 audio_service 接管）
/// - 通过 [EventBus] 暴露 `PlaySongEvent` / `TogglePlayEvent` 等，供任意模块触发
/// - 播放行为日志（play/pause/skip/complete）经 [EventBus] 上报
///
/// 使用：在 `main.dart` 调用 [AudioPlayerService.create]，并把它传入
/// `AudioService.init(() => MelodyAudioHandler(service))` 完成后台集成。
class AudioPlayerService {
  AudioPlayerService._(this._player, this._bus) {
    _player.playerStateStream.listen(_onPlayerState);
    _player.processingStateStream.listen(_onProcessingState);
    _player.positionStream.listen(_onPosition);
    _player.durationStream.listen((d) => _durationMs = d?.inMilliseconds ?? 0);
    // 发射初始空状态，使 StreamProvider 立即解除 loading（song=null）。
    _emit();
  }

  final AudioPlayer _player;
  final EventBus _bus;

  List<Song> _queue = const [];
  int _index = -1;
  PlayMode _mode = PlayMode.sequence;

  // 断点续播：songId -> positionMs
  final Map<String, int> _positions = {};
  String? _lastSongId;
  int _lastPositionMs = 0;
  bool _restoring = false;

  int _positionMs = 0;
  int _durationMs = 0;

  // 状态流（合并后暴露给 UI）
  final _stateController = StreamController<PlayerStateSnapshot>.broadcast();
  Stream<PlayerStateSnapshot> get stateStream => _stateController.stream;

  AudioPlayer get player => _player;

  /// 当前歌曲（可能为 null）。
  Song? get currentSong => (_index >= 0 && _index < _queue.length) ? _queue[_index] : null;
  List<Song> get queue => List.unmodifiable(_queue);
  int get currentIndex => _index;
  PlayMode get mode => _mode;
  bool get isPlaying => _player.playing;
  int get positionMs => _positionMs;
  int get durationMs => _durationMs;
  String? get lastSongId => _lastSongId;
  int get lastPositionMs => _lastPositionMs;

  /// 工厂：创建并加载上次状态。
  static Future<AudioPlayerService> create(EventBus bus) async {
    final player = AudioPlayer();
    final svc = AudioPlayerService._(player, bus);
    await svc._loadPersistedState();
    return svc;
  }

  Future<void> dispose() async {
    _persistTimer?.cancel();
    await _persistState();
    await _player.dispose();
    await _stateController.close();
  }

  // -------------------------------------------------------------------------
  // 队列与播放控制
  // -------------------------------------------------------------------------

  /// 替换队列并从 [startIndex] 开始播放。
  Future<void> playQueue(List<Song> songs, {int startIndex = 0, String? source}) async {
    if (songs.isEmpty) return;
    _queue = List<Song>.of(songs);
    _index = startIndex.clamp(0, songs.length - 1);
    await _applyMode();
    await _loadCurrentAndPlay(resume: false, source: source);
  }

  /// 播放单首（替换队列为单曲）。
  Future<void> playSong(Song song, {String? source}) async {
    await playQueue([song], startIndex: 0, source: source);
  }

  /// 在当前队列中播放指定 songId（若存在）。
  Future<void> playSongById(String songId, {String? source}) async {
    final i = _queue.indexWhere((s) => s.id == songId);
    if (i >= 0) {
      _index = i;
      await _loadCurrentAndPlay(resume: false, source: source);
    }
  }

  /// 把歌曲追加到队列尾部（不切换当前播放）。
  Future<void> enqueue(List<Song> songs) async {
    if (songs.isEmpty) return;
    final wasEmpty = _queue.isEmpty;
    _queue = [..._queue, ...songs];
    if (wasEmpty) {
      _index = 0;
      await _loadCurrentAndPlay(resume: false);
    } else {
      await _applyMode();
    }
  }

  Future<void> toggle() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      if (currentSong == null && _queue.isNotEmpty) {
        _index = 0;
        await _loadCurrentAndPlay(resume: true);
      } else {
        await _player.play();
      }
    }
  }

  Future<void> pause() => _player.pause();

  Future<void> play() async {
    if (currentSong == null && _queue.isNotEmpty) {
      _index = 0;
      await _loadCurrentAndPlay(resume: true);
    } else {
      await _player.play();
    }
  }

  Future<void> next({bool userTriggered = true}) async {
    if (_queue.isEmpty) return;
    if (_mode == PlayMode.repeatOne && !userTriggered) {
      await _player.seek(Duration.zero);
      await _player.play();
      return;
    }
    int nextIdx;
    if (_mode == PlayMode.shuffle) {
      nextIdx = _randomIndex(excluding: _index);
    } else {
      nextIdx = _index + 1;
      if (nextIdx >= _queue.length) {
        // 顺序模式到末尾：停止；shuffle/all 模式回绕
        if (_mode == PlayMode.sequence) {
          await _player.stop();
          _emit();
          return;
        }
        nextIdx = 0;
      }
    }
    if (userTriggered && _index >= 0) {
      _emitBehavior(action: 'skip', positionMs: _positionMs);
    }
    _index = nextIdx;
    await _loadCurrentAndPlay(resume: false, source: currentSong != null ? 'next' : null);
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    int prevIdx = _index - 1;
    if (prevIdx < 0) prevIdx = _queue.length - 1;
    if (_index >= 0) {
      _emitBehavior(action: 'skip', positionMs: _positionMs);
    }
    _index = prevIdx;
    await _loadCurrentAndPlay(resume: false, source: 'previous');
  }

  Future<void> seekTo(int positionMs) async {
    await _player.seek(Duration(milliseconds: positionMs));
  }

  Future<void> stop() async {
    await _player.stop();
    _emit();
  }

  Future<void> clearQueue() async {
    await _player.stop();
    _queue = const [];
    _index = -1;
    await _player.setAudioSource(ConcatenatingAudioSource(children: const []));
    _emit();
  }

  // -------------------------------------------------------------------------
  // 播放模式
  // -------------------------------------------------------------------------

  Future<void> setMode(PlayMode mode) async {
    _mode = mode;
    await _applyMode();
    _emit();
  }

  PlayMode cycleMode() {
    final next = switch (_mode) {
      PlayMode.sequence => PlayMode.shuffle,
      PlayMode.shuffle => PlayMode.repeatOne,
      PlayMode.repeatOne => PlayMode.sequence,
    };
    setMode(next);
    return next;
  }

  Future<void> _applyMode() async {
    switch (_mode) {
      case PlayMode.sequence:
        await _player.setLoopMode(LoopMode.off);
        await _player.setShuffleModeEnabled(false);
        break;
      case PlayMode.shuffle:
        await _player.setLoopMode(LoopMode.all);
        await _player.setShuffleModeEnabled(true);
        break;
      case PlayMode.repeatOne:
        await _player.setLoopMode(LoopMode.one);
        await _player.setShuffleModeEnabled(false);
        break;
    }
  }

  // -------------------------------------------------------------------------
  // 断点续播
  // -------------------------------------------------------------------------

  /// 跳到上次播放的曲目 + position（启动后由 UI 提供按钮触发）。
  Future<void> resumeLast() async {
    final sid = _lastSongId;
    final pos = _lastPositionMs;
    if (sid == null) return;
    // 若当前队列里有该 song，直接定位；否则什么都不做（队列由 library 加载后再调）
    final i = _queue.indexWhere((s) => s.id == sid);
    if (i >= 0) {
      _index = i;
      await _loadCurrentAndPlay(resume: true);
      if (pos > 0) await _player.seek(Duration(milliseconds: pos));
    }
  }

  // -------------------------------------------------------------------------
  // 内部：加载 / 状态同步 / 行为日志
  // -------------------------------------------------------------------------

  Future<void> _loadCurrentAndPlay({required bool resume, String? source}) async {
    final song = currentSong;
    if (song == null) return;
    final pos = resume ? (_positions[song.id] ?? 0) : 0;
    try {
      _restoring = true;
      final sourceList = _queue.map((s) => AudioSource.uri(Uri.file(s.path))).toList();
      await _player.setAudioSource(
        ConcatenatingAudioSource(children: sourceList),
        initialIndex: _index,
        initialPosition: Duration(milliseconds: pos),
      );
      await _player.play();
      _emitBehavior(
        action: 'play',
        positionMs: pos,
        source: source,
      );
    } catch (e) {
      debugPrint('AudioPlayerService._loadCurrentAndPlay failed for ${song.path}: $e');
    } finally {
      _restoring = false;
    }
  }

  void _onPlayerState(PlayerState s) {
    if (s.processingState == ProcessingState.completed) {
      // 自然播完
      if (currentSong != null) {
        _emitBehavior(action: 'complete', positionMs: _durationMs);
      }
      if (_mode == PlayMode.repeatOne) {
        _player.seek(Duration.zero).then((_) => _player.play());
      } else {
        next(userTriggered: false);
      }
      return;
    }
    if (s.playing == false && !_restoring && currentSong != null) {
      _emitBehavior(action: 'pause', positionMs: _positionMs);
    }
    _emit();
  }

  void _onProcessingState(ProcessingState s) {
    if (s == ProcessingState.idle) {
      _emit();
    }
  }

  void _onPosition(Duration d) {
    _positionMs = d.inMilliseconds;
    final sid = currentSong?.id;
    if (sid != null) {
      _positions[sid] = _positionMs;
      _lastSongId = sid;
      _lastPositionMs = _positionMs;
    }
    _emit();
    // 防抖持久化
    _schedulePersist();
  }

  void _emitBehavior({
    required String action,
    required int positionMs,
    String? source,
  }) {
    final song = currentSong;
    if (song == null) return;
    final now = DateTime.now();
    _bus.fire(BehaviorLogEvent(BehaviorLogPayload(
      id: 'log_${now.millisecondsSinceEpoch}_${song.id}_$action',
      songId: song.id,
      action: action,
      positionMs: positionMs,
      ts: now.millisecondsSinceEpoch,
      source: source,
      hourOfDay: now.hour,
      isShuffle: _mode == PlayMode.shuffle,
    )));
    _emit();
  }

  void _emit() {
    _stateController.add(PlayerStateSnapshot(
      song: currentSong,
      index: _index,
      queue: queue,
      mode: _mode,
      playing: _player.playing,
      positionMs: _positionMs,
      durationMs: _durationMs,
    ));
  }

  int _randomIndex({int? excluding}) {
    if (_queue.length == 1) return 0;
    final rnd = DateTime.now().microsecondsSinceEpoch;
    var i = rnd % _queue.length;
    while (i == excluding) {
      i = (i + 1) % _queue.length;
    }
    return i;
  }

  // -------------------------------------------------------------------------
  // 持久化（断点续播）—— 简单 JSON 文件，仅本机使用
  // -------------------------------------------------------------------------

  Timer? _persistTimer;

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(seconds: 2), _persistState);
  }

  Future<void> _persistState() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/melody_player_state.json');
      final payload = {
        'lastSongId': _lastSongId,
        'lastPositionMs': _lastPositionMs,
        'mode': _mode.name,
        'positions': _positions,
      };
      await file.writeAsString(jsonEncode(payload));
    } catch (e) {
      debugPrint('AudioPlayerService._persistState failed: $e');
    }
  }

  Future<void> _loadPersistedState() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/melody_player_state.json');
      if (!file.existsSync()) return;
      final raw = await file.readAsString();
      final m = jsonDecode(raw) as Map<String, dynamic>;
      _lastSongId = m['lastSongId'] as String?;
      _lastPositionMs = (m['lastPositionMs'] as num?)?.toInt() ?? 0;
      final modeName = m['mode'] as String?;
      if (modeName != null) {
        _mode = PlayMode.values.firstWhere(
          (e) => e.name == modeName,
          orElse: () => PlayMode.sequence,
        );
        await _applyMode();
      }
      final pos = m['positions'];
      if (pos is Map) {
        _positions.addAll(pos.map((k, v) => MapEntry(k.toString(), (v as num).toInt())));
      }
    } catch (e) {
      debugPrint('AudioPlayerService._loadPersistedState failed: $e');
    }
  }
}

/// 播放器状态快照（供 UI 订阅）。
class PlayerStateSnapshot {
  const PlayerStateSnapshot({
    required this.song,
    required this.index,
    required this.queue,
    required this.mode,
    required this.playing,
    required this.positionMs,
    required this.durationMs,
  });

  final Song? song;
  final int index;
  final List<Song> queue;
  final PlayMode mode;
  final bool playing;
  final int positionMs;
  final int durationMs;
}

// ---------------------------------------------------------------------------
// MelodyAudioHandler —— audio_service 集成（后台通知 / 锁屏 / 蓝牙线控）
// ---------------------------------------------------------------------------

/// 把 [AudioPlayerService] 的状态/操作桥接到 audio_service，使系统通知栏、
/// 锁屏控件、蓝牙线控可用。在 `main.dart` 通过 `AudioService.init` 注册。
class MelodyAudioHandler extends BaseAudioHandler {
  MelodyAudioHandler(this._svc) {
    _svc.stateStream.listen(_sync);
  }

  final AudioPlayerService _svc;

  void _sync(PlayerStateSnapshot s) {
    final song = s.song;
    mediaItem.add(song == null ? null : _toMediaItem(song));
    if (song != null) {
      queue.add(s.queue.map(_toMediaItem).toList());
    }
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (s.playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: AudioProcessingState.ready,
      playing: s.playing,
      updatePosition: Duration(milliseconds: s.positionMs),
      bufferedPosition: Duration(milliseconds: s.positionMs),
      speed: 1.0,
      queueIndex: s.index,
    ));
  }

  MediaItem _toMediaItem(Song s) => MediaItem(
        id: s.id,
        album: s.album,
        title: s.title,
        artist: s.artist,
        duration: Duration(milliseconds: s.durationMs),
        artUri: s.coverUri == null ? null : Uri.tryParse(s.coverUri!),
      );

  @override
  Future<void> play() => _svc.play();

  @override
  Future<void> pause() => _svc.pause();

  @override
  Future<void> stop() async {
    await _svc.stop();
    await super.stop();
  }

  @override
  Future<void> skipToNext() => _svc.next(userTriggered: true);

  @override
  Future<void> skipToPrevious() => _svc.previous();

  @override
  Future<void> seek(Duration position) => _svc.seekTo(position.inMilliseconds);
}
