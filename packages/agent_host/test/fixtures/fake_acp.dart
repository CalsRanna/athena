import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 测试用的 ACP（Agent Client Protocol）假实现。
Future<void> main(List<String> args) async {
  var nextServerRequestId = 1000;
  var activeToken = 0;
  var inTurn = false;
  int? promptRequestId;
  final permissionWaiters = <int, Completer<Object?>>{};

  void send(Map<String, Object?> record) {
    stdout.writeln(jsonEncode({'jsonrpc': '2.0', ...record}));
  }

  final lines = stdin.transform(utf8.decoder).transform(const LineSplitter());
  await for (final line in lines) {
    if (line.trim().isEmpty) continue;
    final message = (jsonDecode(line) as Map).cast<String, Object?>();
    final id = message['id'];
    final method = message['method'];
    final params = message['params'] is Map
        ? (message['params']! as Map).cast<String, Object?>()
        : <String, Object?>{};

    if (id != null && method == null) {
      // 客户端对服务端请求的响应。
      final waiter = permissionWaiters.remove(id);
      if (waiter != null && !waiter.isCompleted) {
        waiter.complete(message['result']);
      }
      continue;
    }

    void respond(Object? result) {
      if (id is! int) return;
      send({'id': id, 'result': result});
    }

    switch (method) {
      case 'initialize':
        respond({
          'protocolVersion': 1,
          'agentCapabilities': {'loadSession': false},
          'agentInfo': {'name': 'Fake ACP Agent', 'version': '0.1.0'},
        });
      case 'session/new':
        respond({'sessionId': 'acp-session-1'});
      case 'session/prompt':
        promptRequestId = id is int ? id : null;
        final prompt = _extractPrompt(params['prompt']);
        final token = ++activeToken;
        inTurn = true;
        unawaited(
          _runTurn(
            token,
            prompt,
            send,
            () => activeToken == token,
            () => inTurn = false,
            () => promptRequestId,
            () {
              final requestId = ++nextServerRequestId;
              final waiter = Completer<Object?>();
              permissionWaiters[requestId] = waiter;
              send({
                'id': requestId,
                'method': 'session/request_permission',
                'params': {
                  'sessionId': 'acp-session-1',
                  'toolCall': {
                    'toolCallId': 'acp-tool-1',
                    'title': 'Run command',
                    'kind': 'execute',
                    'status': 'in_progress',
                  },
                  'options': [
                    {
                      'optionId': 'allow-1',
                      'name': 'Allow once',
                      'kind': 'allow_once',
                    },
                    {
                      'optionId': 'reject-1',
                      'name': 'Reject',
                      'kind': 'reject_once',
                    },
                  ],
                },
              });
              return waiter.future;
            },
          ),
        );
      case 'session/cancel':
        if (inTurn) {
          activeToken++;
          inTurn = false;
          final requestId = promptRequestId;
          if (requestId != null) {
            send({
              'id': requestId,
              'result': {'stopReason': 'cancelled'},
            });
            promptRequestId = null;
          }
        }
    }
  }
}

String _extractPrompt(Object? prompt) {
  if (prompt is! List) return '';
  final parts = <String>[];
  for (final item in prompt) {
    if (item is Map && item['type'] == 'text' && item['text'] is String) {
      parts.add(item['text'] as String);
    }
  }
  return parts.join();
}

Future<void> _runTurn(
  int token,
  String prompt,
  void Function(Map<String, Object?>) send,
  bool Function() alive,
  void Function() finish,
  int? Function() promptRequestId,
  Future<Object?> Function() requestPermission,
) async {
  final slow = prompt.contains('slow');
  Future<void> pause() =>
      Future<void>.delayed(Duration(milliseconds: slow ? 120 : 5));
  void update(Map<String, Object?> update) {
    if (alive()) {
      send({
        'method': 'session/update',
        'params': {'sessionId': 'acp-session-1', 'update': update},
      });
    }
  }

  update({
    'sessionUpdate': 'agent_thought_chunk',
    'content': {'type': 'text', 'text': '想一下。'},
  });
  await pause();
  if (!alive()) return;
  update({
    'sessionUpdate': 'tool_call',
    'toolCallId': 'acp-tool-1',
    'title': 'Run command',
    'kind': 'execute',
    'status': 'in_progress',
    'rawInput': {'command': 'echo hi'},
  });
  await pause();
  if (!alive()) return;

  final permission = (await requestPermission()) as Map?;
  final outcome = permission?['outcome'];
  final selected = outcome is Map && outcome['outcome'] == 'selected'
      ? outcome['optionId']
      : null;
  if (!alive()) return;

  update({
    'sessionUpdate': 'tool_call_update',
    'toolCallId': 'acp-tool-1',
    'status': 'completed',
    'content': [
      {
        'type': 'content',
        'content': {'type': 'text', 'text': 'hi\n'},
      },
    ],
  });
  await pause();
  if (!alive()) return;

  update({
    'sessionUpdate': 'tool_call',
    'toolCallId': 'acp-tool-2',
    'title': 'Edit file',
    'kind': 'edit',
    'status': 'in_progress',
    'rawInput': {'path': 'a.txt'},
  });
  update({
    'sessionUpdate': 'tool_call_update',
    'toolCallId': 'acp-tool-2',
    'status': 'completed',
    'content': [
      {'type': 'diff', 'path': 'a.txt', 'oldText': 'old\n', 'newText': 'new\n'},
    ],
  });
  update({
    'sessionUpdate': 'plan',
    'entries': [
      {'content': 'Step one', 'priority': 'high', 'status': 'pending'},
    ],
  });
  await pause();
  if (!alive()) return;
  update({
    'sessionUpdate': 'agent_message_chunk',
    'content': {'type': 'text', 'text': '你好，'},
  });
  update({
    'sessionUpdate': 'agent_message_chunk',
    'content': {'type': 'text', 'text': 'ACP 回复：$prompt（权限=$selected）'},
  });
  await pause();
  if (!alive()) return;
  finish();
  final requestId = promptRequestId();
  if (requestId != null) {
    send({
      'id': requestId,
      'result': {'stopReason': 'end_turn'},
    });
  }
}
