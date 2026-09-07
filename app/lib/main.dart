import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/event_bus.dart';
import 'core/providers.dart';
import 'data/repositories/playlist_repo.dart';
import 'ai/agent_client.dart';
import 'player/audio_player_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. 全局事件总线
  final bus = EventBus();

  // 2. 播放器服务（just_audio + 断点续播加载）
  final player = await AudioPlayerService.create(bus);

  // 3. drift 持久化（歌单/收藏/行为日志）
  final repo = await PlaylistRepo.create();

  // 4. Agent 配置（baseUrl / token）
  final cfgStore = await AgentConfigStore.create();

  // 5. audio_service 接管后台播放 / 通知栏 / 锁屏 / 蓝牙线控
  // 暂时禁用：audio_service 在 MuMu 模拟器上触发原生侧 FATAL EXCEPTION
  //（MethodChannel reply 崩溃，非 Dart 侧可 catch）。真机测试时恢复。
  // TODO: 真机环境恢复 AudioService.init
  /*
  try {
    await AudioService.init(
      builder: () => MelodyAudioHandler(player),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'melody.app.player',
        androidNotificationChannelName: 'Melody 播放',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
  } catch (e) {
    debugPrint('AudioService.init failed (non-fatal): $e');
  }
  */

  runApp(
    ProviderScope(
      overrides: [
        eventBusProvider.overrideWith((ref) => bus),
        audioPlayerServiceProvider.overrideWith((ref) => player),
        playlistRepoProvider.overrideWith((ref) => repo),
        agentConfigStoreProvider.overrideWith((ref) => cfgStore),
      ],
      child: const MelodyApp(),
    ),
  );
}
