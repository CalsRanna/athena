import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 测试用的 Claude Code stream-json 假实现。
Future<void> main(List<String> args) async {
  final resumed = args.contains('--resume');
  var sessionId = 'claude-session-1';
  final resumeIndex = args.indexOf('--resume');
  if (resumeIndex >= 0 && resumeIndex + 1 < args.length) {
    sessionId = args[resumeIndex + 1];
  }
  final controlWaiters = <String, Completer<Map<String, Object?>>>{};

  void send(Map<String, Object?> record) {
    stdout.writeln(jsonEncode({...record, 'session_id': sessionId}));
  }

  send({'type': 'system', 'subtype': 'init', 'cwd': Directory.current.path});
  if (resumed) {
    send({'type': 'system', 'subtype': 'resumed', 'from': sessionId});
  }

  final lines = stdin.transform(utf8.decoder).transform(const LineSplitter());
  await for (final line in lines) {
    if (line.trim().isEmpty) continue;
    final message = (jsonDecode(line) as Map).cast<String, Object?>();
    final type = message['type'];
    if (type == 'control_response') {
      final response = message['response'];
      if (response is Map) {
        final data = response.cast<String, Object?>();
        final requestId = data['request_id'];
        if (requestId is String) {
          final waiter = controlWaiters.remove(requestId);
          final inner = data['response'];
          if (waiter != null && !waiter.isCompleted) {
            waiter.complete(
              inner is Map
                  ? inner.cast<String, Object?>()
                  : <String, Object?>{},
            );
          }
        }
      }
      continue;
    }
    if (type != 'user') continue;
    final prompt = _extractText(message['message']);
    unawaited(_runTurn(prompt, send, controlWaiters));
  }
}

String _extractText(Object? message) {
  if (message is! Map) return '';
  final content = message['content'];
  if (content is String) return content;
  if (content is! List) return '';
  final parts = <String>[];
  for (final block in content) {
    if (block is Map && block['type'] == 'text' && block['text'] is String) {
      parts.add(block['text'] as String);
    }
  }
  return parts.join();
}

Future<void> _runTurn(
  String prompt,
  void Function(Map<String, Object?>) send,
  Map<String, Completer<Map<String, Object?>>> controlWaiters,
) async {
  final approve = prompt.contains('approve');
  final ask = prompt.contains('ask');
  final slow = prompt.contains('slow');
  Future<void> pause() =>
      Future<void>.delayed(Duration(milliseconds: slow ? 120 : 5));

  if (ask) {
    send({
      'type': 'stream_event',
      'event': {
        'type': 'content_block_delta',
        'index': 0,
        'delta': {'type': 'thinking_delta', 'thinking': '想一下。'},
      },
    });
    await pause();
    final waiter = Completer<Map<String, Object?>>();
    controlWaiters['ctrl-q1'] = waiter;
    send({
      'type': 'control_request',
      'request_id': 'ctrl-q1',
      'request': {
        'subtype': 'can_use_tool',
        'tool_name': 'AskUserQuestion',
        'display_name': 'AskUserQuestion',
        'tool_use_id': 'toolu_q1',
        'input': {
          'questions': [
            {
              'question': '继续吗？',
              'header': '确认',
              'multiSelect': false,
              'options': [
                {'label': '是', 'description': '继续执行'},
                {'label': '否', 'description': '停止执行'},
              ],
            },
          ],
        },
      },
    });
    final answer = await waiter.future.timeout(const Duration(seconds: 5));
    final updated = answer['updatedInput'];
    String? answerText;
    if (updated is Map && updated['answers'] is Map) {
      answerText = '${(updated['answers'] as Map)['继续吗？']}';
    }
    await pause();
    send({
      'type': 'stream_event',
      'event': {
        'type': 'content_block_delta',
        'index': 1,
        'delta': {
          'type': 'text_delta',
          'text': 'Claude 回复：$prompt（回答=$answerText）',
        },
      },
    });
    send({
      'type': 'result',
      'subtype': 'success',
      'is_error': false,
      'result': 'Claude 回复：$prompt（回答=$answerText）',
      'total_cost_usd': 0.0123,
      'modelUsage': {
        'claude-sonnet-4-5': {
          'inputTokens': 100,
          'outputTokens': 20,
          'cacheReadInputTokens': 5,
          'cacheCreationInputTokens': 2,
          'costUSD': 0.0123,
        },
      },
    });
    return;
  }

  send({
    'type': 'stream_event',
    'event': {
      'type': 'content_block_delta',
      'index': 0,
      'delta': {'type': 'thinking_delta', 'thinking': '想一下。'},
    },
  });
  await pause();
  send({
    'type': 'stream_event',
    'event': {
      'type': 'content_block_delta',
      'index': 1,
      'delta': {'type': 'text_delta', 'text': '你好，'},
    },
  });
  await pause();

  final input = approve
      ? <String, Object?>{'command': 'rm -rf /tmp/x'}
      : <String, Object?>{'command': 'echo hi'};
  send({
    'type': 'assistant',
    'message': {
      'role': 'assistant',
      'content': [
        {'type': 'tool_use', 'id': 'toolu_1', 'name': 'Bash', 'input': input},
      ],
    },
  });

  String? behavior;
  if (approve) {
    final waiter = Completer<Map<String, Object?>>();
    controlWaiters['ctrl-1'] = waiter;
    send({
      'type': 'control_request',
      'request_id': 'ctrl-1',
      'request': {
        'subtype': 'can_use_tool',
        'tool_name': 'Bash',
        'display_name': 'Bash',
        'input': input,
        'description': '执行命令',
        'tool_use_id': 'toolu_1',
      },
    });
    final answer = await waiter.future.timeout(const Duration(seconds: 5));
    behavior = answer['behavior'] as String?;
  }
  await pause();

  if (behavior == 'deny') {
    send({
      'type': 'user',
      'message': {
        'role': 'user',
        'content': [
          {
            'type': 'tool_result',
            'tool_use_id': 'toolu_1',
            'content': [
              {'type': 'text', 'text': 'denied'},
            ],
            'is_error': true,
          },
        ],
      },
    });
  } else {
    send({
      'type': 'user',
      'message': {
        'role': 'user',
        'content': [
          {
            'type': 'tool_result',
            'tool_use_id': 'toolu_1',
            'content': [
              {'type': 'text', 'text': 'hi\n'},
            ],
            'is_error': false,
          },
        ],
      },
    });
  }
  await pause();
  final suffix = behavior == null ? '' : '（行为=$behavior）';
  send({
    'type': 'stream_event',
    'event': {
      'type': 'content_block_delta',
      'index': 2,
      'delta': {'type': 'text_delta', 'text': 'Claude 回复：$prompt$suffix'},
    },
  });
  send({
    'type': 'result',
    'subtype': 'success',
    'is_error': false,
    'result': 'Claude 回复：$prompt$suffix',
    'total_cost_usd': 0.0123,
    'modelUsage': {
      'claude-sonnet-4-5': {
        'inputTokens': 100,
        'outputTokens': 20,
        'cacheReadInputTokens': 5,
        'cacheCreationInputTokens': 2,
        'costUSD': 0.0123,
      },
    },
  });
}
