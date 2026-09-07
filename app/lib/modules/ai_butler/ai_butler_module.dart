import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ai/agent_client.dart';
import '../../core/event_bus.dart';
import '../../core/icon_resolver.dart';
import '../../core/module_registry.dart';
import '../../core/providers.dart';
import '../../data/models.dart';
import '../../theme/cards/chat_card.dart';
import '../../theme/cards/glass_surface.dart';
import '../../theme/cards/recommend_card.dart';
import '../../theme/tokens.dart';

/// AIButlerModule —— AI 管家模块（client-spec §1 / §8）。
///
/// 聊天 UI + 推荐卡片渲染 + 写操作确认（建歌单前弹确认对话框）。
class AIButlerModule implements ModuleContract {
  @override
  ModuleDefinition definition() => ModuleDefinition(
        id: 'ai_butler',
        title: 'AI 管家',
        iconToken: 'ai_butler',
        selectedIconToken: 'ai_butler_filled',
        pageBuilder: (_) => const AIChatPage(),
      );
}

class _ChatTurn {
  _ChatTurn({required this.role, this.text = '', this.streaming = false});
  final String role; // 'user' | 'assistant'
  String text;
  List<RecommendCard> cards = const [];
  bool streaming;
}

const _systemPrompt = '你是 Melody 音乐管家，基于用户本机曲库回答与推荐。'
    '可用工具：query_library / recommend / analyze_pref / create_playlist。'
    '建歌单前需用户在客户端确认。回答简洁，给出理由。';

class AIChatPage extends ConsumerStatefulWidget {
  const AIChatPage({super.key});

  @override
  ConsumerState<AIChatPage> createState() => _AIChatPageState();
}

class _AIChatPageState extends ConsumerState<AIChatPage> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final List<_ChatTurn> _turns = [];
  StreamSubscription<dynamic>? _busSub;
  StreamSubscription<AgentEvent>? _streamSub;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    // 监听其它模块发来的 OpenAIChatEvent，自动发送
    _busSub = ref.read(eventBusProvider).on<OpenAIChatEvent>().listen((e) {
      _controller.text = e.text;
      _send();
    });
    // 初始问候
    _turns.add(_ChatTurn(
      role: 'assistant',
      text: '你好，我是你的音乐管家。可以问我"推荐适合夜里听的歌"或"帮我建一个加班歌单"。',
    ));
  }

  @override
  void dispose() {
    _busSub?.cancel();
    _streamSub?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    _controller.clear();
    setState(() {
      _turns.add(_ChatTurn(role: 'user', text: text));
      _turns.add(_ChatTurn(role: 'assistant', streaming: true));
      _sending = true;
    });
    _scrollToBottom();

    final agent = ref.read(agentClientProvider);
    final messages = <ChatMessage>[
      const ChatMessage(role: 'system', content: _systemPrompt),
      ..._turns
          .where((t) => t.role == 'user' || (t.role == 'assistant' && t.text.isNotEmpty))
          .map((t) => ChatMessage(role: t.role, content: t.text)),
    ];
    // 最后一条 assistant 是空 streaming 占位，移除以免发空 content
    if (messages.last.role == 'assistant' && messages.last.content.isEmpty) {
      messages.removeLast();
    }

    _streamSub?.cancel();
    final assistantIdx = _turns.length - 1;
    _streamSub = agent.streamChat(messages).listen(
      (event) => _onAgentEvent(event, assistantIdx),
      onDone: () {
        setState(() {
          _turns[assistantIdx].streaming = false;
          _sending = false;
        });
      },
      onError: (e) {
        setState(() {
          _turns[assistantIdx].streaming = false;
          _turns[assistantIdx].text += '\n[出错：$e]';
          _sending = false;
        });
      },
    );
  }

  void _onAgentEvent(AgentEvent event, int idx) {
    switch (event) {
      case AgentEventToken(:final text):
        setState(() {
          _turns[idx].text += text;
        });
        _scrollToBottom();
      case AgentEventToolCall():
        // MVP：不在 UI 显式展示，可按需加调试气泡
        break;
      case AgentEventToolResult():
        break;
      case AgentEventCard(:final kind, :final title, :final songIds, :final reason):
        final card = RecommendCard(
          title: title.isEmpty ? '推荐' : title,
          reason: reason,
          songIds: songIds,
          onPlay: () => _onCardPlay(songIds),
          metadata: {'kind': kind},
        );
        setState(() {
          _turns[idx].cards = [..._turns[idx].cards, card];
        });
        _scrollToBottom();
        // 写操作确认（建歌单意图）
        if (kind == 'playlist_create' || title.contains('歌单')) {
          _confirmCreatePlaylist(title: title, songIds: songIds, reason: reason);
        }
      case AgentEventDone():
        setState(() {
          _turns[idx].streaming = false;
        });
      case AgentEventError(:final message):
        setState(() {
          _turns[idx].text += '\n[错误：$message]';
          _turns[idx].streaming = false;
        });
    }
  }

  Future<void> _onCardPlay(List<String> songIds) async {
    if (songIds.isEmpty) return;
    final songs = await ref.read(songLibraryProvider.future);
    final list = songs.where((s) => songIds.contains(s.id)).toList();
    if (list.isEmpty) {
      _toast('本机未匹配到这些曲目');
      return;
    }
    ref.read(audioPlayerServiceProvider).playQueue(list, source: 'ai_butler');
  }

  /// 写操作确认（参考 Musio）：收到"建歌单"意图时**必须先弹确认**，
  /// 用户同意后才调 [PlaylistRepo.createPlaylistFromIntent] 落盘并播放。
  Future<void> _confirmCreatePlaylist({
    required String title,
    required List<String> songIds,
    required String reason,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final t = Theme.of(ctx).extension<ThemeTokens>()!;
        return AlertDialog(
          backgroundColor: t.surface,
          title: Text(
            'AI 想为你建歌单',
            style: TextStyle(color: t.textPrimary),
          ),
          content: Text(
            '《$title》\n包含 ${songIds.length} 首\n理由：$reason\n\n是否创建并播放？',
            style: TextStyle(color: t.textSecondary, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('取消', style: TextStyle(color: t.textSecondary)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('创建并播放', style: TextStyle(color: t.primary)),
            ),
          ],
        );
      },
    );
    if (!context.mounted) return;
    if (ok != true) return;
    final repo = ref.read(playlistRepoProvider);
    final pl = await repo.createPlaylistFromIntent(title, songIds);
    if (!context.mounted) return;
    _toast('已创建歌单《${pl.name}》');
    await _onCardPlay(songIds);
    ref.invalidate(playlistsProvider);
  }

  void _toast(String msg) {
    final t = Theme.of(context).extension<ThemeTokens>()!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: TextStyle(color: t.textPrimary)),
        backgroundColor: t.surface,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                t.spaceUnit * 2,
                t.spaceUnit * 1.5,
                t.spaceUnit * 2,
                t.spaceUnit,
              ),
              child: Row(
                children: [
                  Icon(resolveIconToken('ai_butler'), color: t.accent, size: 22),
                  SizedBox(width: t.spaceUnit),
                  Text(
                    'AI 管家',
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: EdgeInsets.fromLTRB(
                  t.spaceUnit * 2,
                  0,
                  t.spaceUnit * 2,
                  t.spaceUnit * 2,
                ),
                itemCount: _turns.length,
                itemBuilder: (_, i) {
                  final turn = _turns[i];
                  return Padding(
                    padding: EdgeInsets.only(bottom: t.spaceUnit * 1.2),
                    child: ChatCard(
                      role: turn.role,
                      text: turn.text.isEmpty && turn.streaming ? '思考中…' : turn.text,
                      cards: turn.cards,
                      streaming: turn.streaming && turn.text.isNotEmpty,
                    ),
                  );
                },
              ),
            ),
            _Composer(
              controller: _controller,
              onSend: _send,
              disabled: _sending,
            ),
          ],
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.onSend,
    required this.disabled,
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        t.spaceUnit * 2,
        t.spaceUnit,
        t.spaceUnit * 2,
        t.spaceUnit * 2,
      ),
      child: GlassSurface(
        radius: t.radiusXl,
        padding: EdgeInsets.symmetric(
          horizontal: t.spaceUnit * 1.5,
          vertical: t.spaceUnit * 0.5,
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                style: TextStyle(color: t.textPrimary, fontSize: 15),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: '问问 AI 管家…',
                  hintStyle: TextStyle(color: t.textSecondary),
                ),
                onSubmitted: (_) => onSend(),
              ),
            ),
            SizedBox(width: t.spaceUnit),
            GlassSurface(
              onTap: disabled ? null : onSend,
              radius: t.radiusXl,
              opacity: disabled ? 0.3 : t.glassOpacity + 0.15,
              padding: EdgeInsets.all(t.spaceUnit * 1.2),
              child: Icon(
                resolveIconToken('send'),
                color: disabled ? t.textSecondary : t.primary,
                size: 18,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
