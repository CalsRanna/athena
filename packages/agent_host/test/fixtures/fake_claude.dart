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
    if (message['type'] != 'user') continue;
    final inner = message['message'];
    final prompt = _extractText(inner);
    unawaited(_runTurn(prompt, send));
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
) async {
  final slow = prompt.contains('slow');
  Future<void> pause() =>
      Future<void>.delayed(Duration(milliseconds: slow ? 120 : 5));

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
  send({
    'type': 'assistant',
    'message': {
      'role': 'assistant',
      'content': [
        {
          'type': 'tool_use',
          'id': 'toolu_1',
          'name': 'Bash',
          'input': {'command': 'echo hi'},
        },
      ],
    },
  });
  await pause();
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
  await pause();
  send({
    'type': 'stream_event',
    'event': {
      'type': 'content_block_delta',
      'index': 2,
      'delta': {'type': 'text_delta', 'text': 'Claude 回复：$prompt'},
    },
  });
  send({
    'type': 'result',
    'subtype': 'success',
    'is_error': false,
    'result': 'Claude 回复：$prompt',
  });
}
