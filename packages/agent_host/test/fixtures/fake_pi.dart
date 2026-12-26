import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 测试用的 Pi RPC 假实现：按固定剧本回复 get_state / prompt / abort。
Future<void> main(List<String> args) async {
  var activeToken = 0;
  var inTurn = false;

  void send(Map<String, Object?> record) {
    stdout.writeln(jsonEncode(record));
  }

  final lines = stdin.transform(utf8.decoder).transform(const LineSplitter());
  await for (final line in lines) {
    if (line.trim().isEmpty) continue;
    final message = (jsonDecode(line) as Map).cast<String, Object?>();
    final id = message['id'];
    final type = message['type'];

    void respond({bool success = true, Object? data, String? error}) {
      if (id is! String) return;
      final record = <String, Object?>{
        'id': id,
        'type': 'response',
        'command': type,
        'success': success,
        'data': data,
      };
      if (error != null) record['error'] = error;
      send(record);
    }

    switch (type) {
      case 'get_state':
        respond(
          data: {
            'sessionId': 'pi-session-1',
            'thinkingLevel': 'off',
            'isStreaming': false,
          },
        );
      case 'prompt':
        final prompt = message['message'] is String
            ? message['message'] as String
            : '';
        respond(data: {'disposition': 'started'});
        final token = ++activeToken;
        inTurn = true;
        unawaited(
          _runTurn(
            token,
            prompt,
            send,
            () => activeToken == token,
            () => inTurn = false,
          ),
        );
      case 'abort':
        respond();
        if (inTurn) {
          activeToken++;
          inTurn = false;
          send({'type': 'agent_settled', 'aborted': true});
        }
    }
  }
}

Future<void> _runTurn(
  int token,
  String prompt,
  void Function(Map<String, Object?>) send,
  bool Function() alive,
  void Function() finish,
) async {
  final slow = prompt.contains('slow');
  Future<void> pause() =>
      Future<void>.delayed(Duration(milliseconds: slow ? 120 : 5));
  void emit(Map<String, Object?> record) {
    if (alive()) send(record);
  }

  emit({'type': 'agent_start'});
  emit({
    'type': 'message_update',
    'assistantMessageEvent': {'type': 'thinking_delta', 'delta': '想一下。'},
  });
  await pause();
  if (!alive()) return;
  emit({
    'type': 'tool_execution_start',
    'toolCallId': 'call-1',
    'toolName': 'bash',
    'args': {'command': 'echo hi'},
  });
  await pause();
  if (!alive()) return;
  emit({
    'type': 'tool_execution_end',
    'toolCallId': 'call-1',
    'toolName': 'bash',
    'result': {
      'content': [
        {'type': 'text', 'text': 'hi\n'},
      ],
    },
    'isError': false,
  });
  await pause();
  if (!alive()) return;
  emit({
    'type': 'message_update',
    'assistantMessageEvent': {'type': 'text_delta', 'delta': '你好，'},
  });
  emit({
    'type': 'message_update',
    'assistantMessageEvent': {'type': 'text_delta', 'delta': 'Pi 回复：$prompt'},
  });
  await pause();
  if (!alive()) return;
  finish();
  emit({'type': 'agent_settled'});
}
