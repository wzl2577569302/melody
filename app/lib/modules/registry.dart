import '../core/module_registry.dart';
import 'ai_butler/ai_butler_module.dart';
import 'library/library_module.dart';
import 'mine/mine_module.dart';
import 'player/player_module.dart';
import 'playlist/playlist_module.dart';
import 'search/search_module.dart';
import 'settings/settings_module.dart';

/// registerAllModules —— 各模块自注册入口（client-spec §3.1）。
///
/// 在 `app.dart` 启动时调用一次；之后由 `ModuleRegistry.loadEnabled` 按
/// `module_config.yaml` 的 enabled/order 过滤排序生成导航。
///
/// 注意：library/playlist/search/player 仍需注册（其页面类被"我的"页面复用），
/// 但在 module_config.yaml 中 enabled:false，不作为 Tab 出现。
void registerAllModules(ModuleRegistry reg) {
  reg.register(MineModule().definition());
  reg.register(LibraryModule().definition());
  reg.register(PlayerModule().definition());
  reg.register(PlaylistModule().definition());
  reg.register(SearchModule().definition());
  reg.register(AIButlerModule().definition());
  reg.register(SettingsModule().definition());
}
