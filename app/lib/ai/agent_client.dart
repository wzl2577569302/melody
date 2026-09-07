import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../data/models.dart';

/// AgentEvent —— shared-contracts §3 SSE 事件类型的 Dart 表达。
sealed class AgentEvent {
  const AgentEvent();
}

class AgentEventToken extends AgentEvent {
  const AgentEventToken(this.text);
  final String text;
}

class AgentEventToolCall extends AgentEvent {
  const AgentEventToolCall(this.name, this.args);
  final String name;
  final Map<String, dynamic> args;
}

class AgentEventToolResult extends AgentEvent {
  const AgentEventToolResult(this.name, this.data);
  final String name;
  final Map<String, dynamic> data;
}

class AgentEventCard extends AgentEvent {
  const AgentEventCard({
    required this.kind,
    required this.title,
    required this.songIds,
    required this.reason,
    required this.raw,
  });

  final String kind; // 'recommend' / 'playlist_create' / ...
  final String title;
  final List<String> songIds;
  final String reason;
  final Map<String, dynamic> raw;
}

class AgentEventDone extends AgentEvent {
  const AgentEventDone(this.usage);
  final Map<String, dynamic> usage;
}

class AgentEventError extends AgentEvent {
  const AgentEventError(this.message);
  final String message;
}

// ---------------------------------------------------------------------------
// AgentConfig + 持久化
// ---------------------------------------------------------------------------

/// Agent 连接配置（shared-contracts §2）。
@immutable
class AgentConfig {
  /// 模拟器默认 `http://10.0.2.2:8080`（Android 模拟器访问宿主机的特殊地址）。
  /// 真机环境需在设置页面改为实际 IP 或 Tailscale 地址。
  const AgentConfig({this.baseUrl = 'http://10.0.2.2:8080', this.token = 'YOUR_LOCAL_TOKEN'});

  final String baseUrl;
  final String token; // Bearer Token，可空

  AgentConfig copyWith({String? baseUrl, String? token}) =>
      AgentConfig(baseUrl: baseUrl ?? this.baseUrl, token: token ?? this.token);

  Map<String, dynamic> toJson() => {'baseUrl': baseUrl, 'token': token};

  factory AgentConfig.fromJson(Map<String, dynamic> json) => AgentConfig(
        baseUrl: json['baseUrl'] as String? ?? 'http://10.0.2.2:8080',
        token: json['token'] as String? ?? 'change-me-agent-token',
      );
}

/// 配置持久化（path_provider + JSON 文件，仅本机）。
class AgentConfigStore extends ChangeNotifier {
  AgentConfigStore._(this._config);

  AgentConfig _config;
  AgentConfig get config => _config;

  static Future<AgentConfigStore> create() async {
    AgentConfig cfg = const AgentConfig();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/melody_agent_config.json');
      if (file.existsSync()) {
        final raw = await file.readAsString();
        final m = jsonDecode(raw);
        if (m is Map<String, dynamic>) {
          cfg = AgentConfig.fromJson(m);
        }
      }
    } catch (e) {
      debugPrint('AgentConfigStore.create failed: $e');
    }
    return AgentConfigStore._(cfg);
  }

  Future<void> update(AgentConfig config) async {
    _config = config;
    notifyListeners();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/melody_agent_config.json');
      await file.writeAsString(jsonEncode(_config.toJson()));
    } catch (e) {
      debugPrint('AgentConfigStore.update failed: $e');
    }
  }
}

// ---------------------------------------------------------------------------
// AgentClient
// ---------------------------------------------------------------------------

/// AgentClient —— 调 shared-contracts §2/§3 的 REST + SSE。
///
/// - [streamChat]：POST `/api/chat`，**SSE 流式**，解析 `token/tool_call/tool_result/card/done/error`。
/// - [syncLibrary]：POST `/api/library/sync`，**songs 序列化时去掉 path 字段**（§4 红线）。
/// - [logBehavior]：POST `/api/behavior/log`。
/// - 鉴权：`Authorization: Bearer <token>`。
class AgentClient {
  AgentClient(this._store);
  final AgentConfigStore _store;

  AgentConfig get _config => _store.config;

  // -- SSE 流式对话 --------------------------------------------------------

  /// 发起一次对话；返回 SSE 事件流。`enableTools` 默认 true（shared-contracts §2）。
  Stream<AgentEvent> streamChat(
    List<ChatMessage> messages, {
    bool enableTools = true,
  }) async* {
    final cfg = _config;
    final uri = Uri.parse('${cfg.baseUrl}/api/chat');
    final req = http.Request('POST', uri)
      ..headers['Authorization'] = cfg.token.isEmpty ? '' : 'Bearer ${cfg.token}'
      ..headers['Content-Type'] = 'application/json'
      ..headers['Accept'] = 'text/event-stream'
      ..body = jsonEncode({
        'messages': messages.map((m) => m.toJson()).toList(),
        'enableTools': enableTools,
        'stream': true,
      });

    final client = http.Client();
    http.StreamedResponse response;
    try {
      response = await client.send(req);
    } catch (e) {
      yield AgentEventError('网络错误：$e');
      client.close();
      return;
    }

    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      client.close();
      yield AgentEventError('HTTP ${response.statusCode}: $body');
      return;
    }

    // SSE 解析：按行累积，空行触发一个事件分发。
    final buffer = StringBuffer();
    final lineTransformer = utf8.decoder.bind(response.stream).transform(const LineSplitter());

    await for (final line in lineTransformer) {
      if (line.isEmpty) {
        if (buffer.isNotEmpty) {
          final event = _parseSseEvent(buffer.toString());
          if (event != null) yield event;
          buffer.clear();
        }
        continue;
      }
      if (line.startsWith('data:')) {
        final payload = line.substring(5).trim();
        if (payload.isNotEmpty) {
          if (buffer.isNotEmpty) buffer.write('\n');
          buffer.write(payload);
        }
      } else if (line.startsWith(':')) {
        // SSE comment / heartbeat，忽略
        continue;
      }
    }
    if (buffer.isNotEmpty) {
      final event = _parseSseEvent(buffer.toString());
      if (event != null) yield event;
    }
    client.close();
  }

  AgentEvent? _parseSseEvent(String raw) {
    Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      json = decoded;
    } catch (_) {
      return null;
    }
    final type = json['type'] as String?;
    switch (type) {
      case 'token':
        return AgentEventToken((json['text'] as String?) ?? '');
      case 'tool_call':
        return AgentEventToolCall(
          (json['name'] as String?) ?? '',
          (json['args'] as Map?)?.cast<String, dynamic>() ?? const {},
        );
      case 'tool_result':
        return AgentEventToolResult(
          (json['name'] as String?) ?? '',
          (json['data'] as Map?)?.cast<String, dynamic>() ?? const {},
        );
      case 'card':
        return AgentEventCard(
          kind: (json['kind'] as String?) ?? 'recommend',
          title: (json['title'] as String?) ?? '',
          songIds: (json['songIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
          reason: (json['reason'] as String?) ?? '',
          raw: json,
        );
      case 'done':
        return AgentEventDone(
          (json['usage'] as Map?)?.cast<String, dynamic>() ?? const {},
        );
      case 'error':
        return AgentEventError((json['message'] as String?) ?? '未知错误');
      default:
        return null;
    }
  }

  // -- 库同步 -------------------------------------------------------------

  /// POST `/api/library/sync`。**songs 序列化时去掉 path 字段**（shared-contracts §4 红线）。
  Future<int> syncLibrary(List<Song> songs, List<String> deletedIds) async {
    final cfg = _config;
    final uri = Uri.parse('${cfg.baseUrl}/api/library/sync');
    final body = jsonEncode({
      'songs': songs.map((s) => s.toSyncJson()).toList(), // 剥离 path
      'deletedIds': deletedIds,
    });
    final res = await http.post(
      uri,
      headers: {
        'Authorization': cfg.token.isEmpty ? '' : 'Bearer ${cfg.token}',
        'Content-Type': 'application/json',
      },
      body: body,
    );
    if (res.statusCode != 200) {
      throw AgentClientException('syncLibrary HTTP ${res.statusCode}: ${res.body}');
    }
    final m = jsonDecode(res.body);
    if (m is Map<String, dynamic>) {
      return (m['accepted'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  // -- 行为日志 -----------------------------------------------------------

  /// POST `/api/behavior/log`（单条）。
  Future<void> logBehavior(BehaviorLog log) async {
    final cfg = _config;
    final uri = Uri.parse('${cfg.baseUrl}/api/behavior/log');
    final res = await http.post(
      uri,
      headers: {
        'Authorization': cfg.token.isEmpty ? '' : 'Bearer ${cfg.token}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(log.toJson()),
    );
    if (res.statusCode != 200) {
      throw AgentClientException('logBehavior HTTP ${res.statusCode}: ${res.body}');
    }
  }

  /// POST `/api/behavior/batch`（批量，shared-contracts §2 端点清单）。
  Future<int> logBehaviorBatch(List<BehaviorLog> logs) async {
    if (logs.isEmpty) return 0;
    final cfg = _config;
    final uri = Uri.parse('${cfg.baseUrl}/api/behavior/batch');
    final res = await http.post(
      uri,
      headers: {
        'Authorization': cfg.token.isEmpty ? '' : 'Bearer ${cfg.token}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(logs.map((l) => l.toJson()).toList()),
    );
    if (res.statusCode != 200) {
      throw AgentClientException('logBehaviorBatch HTTP ${res.statusCode}: ${res.body}');
    }
    final m = jsonDecode(res.body);
    if (m is Map<String, dynamic>) {
      return (m['accepted'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  // -- 健康检查 -----------------------------------------------------------

  Future<String?> health() async {
    final cfg = _config;
    try {
      final res = await http.get(
        Uri.parse('${cfg.baseUrl}/health'),
        headers: {
          'Authorization': cfg.token.isEmpty ? '' : 'Bearer ${cfg.token}',
        },
      ).timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return null;
      final m = jsonDecode(res.body);
      if (m is Map<String, dynamic>) {
        return (m['provider'] as String?) ?? 'unknown';
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}

class AgentClientException implements Exception {
  const AgentClientException(this.message);
  final String message;
  @override
  String toString() => 'AgentClientException: $message';
}
