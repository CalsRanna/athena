import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 测试用的 Codex app-server 假实现。
Future<void> main(List<String> args) async {
  var activeToken = 0;
  var inTurn = false;
  var turnNumber = 0;
  var currentTurnId = '';
  final approvalWaiters = <Object, Completer<Map<String, Object?>>>{};

  void send(Map<String, Object?> record) {
    stdout.writeln(jsonEncode(record));
  }

  final lines = stdin.transform(utf8.decoder).transform(const LineSplitter());
  await for (final line in lines) {
    if (line.trim().isEmpty) continue;
    final message = (jsonDecode(line) as Map).cast<String, Object?>();
    final id = message['id'];
    final method = message['method'];
    if (method == null && id != null) {
      final waiter = approvalWaiters.remove(id);
      final result = message['result'];
      if (waiter != null && !waiter.isCompleted) {
        waiter.complete(
          result is Map ? result.cast<String, Object?>() : <String, Object?>{},
        );
      }
      continue;
    }
    final params = message['params'] is Map
        ? (message['params']! as Map).cast<String, Object?>()
        : <String, Object?>{};

    void respond(Object? result) {
      if (id == null) return;
      send({'id': id, 'result': result});
    }

    switch (method) {
      case 'initialize':
        respond({
          'userAgent': 'athena/0.180.0 (Mac OS; arm64)',
          'codexHome': '/tmp/codex-home',
          'platformFamily': 'unix',
          'platformOs': 'macos',
        });
      case 'initialized':
        break;
      case 'thread/start':
        respond({
          'thread': {'id': 'codex-thread-1'},
        });
      case 'turn/start':
        turnNumber += 1;
        currentTurnId = 'turn-$turnNumber';
        respond({
          'turn': {'id': currentTurnId},
        });
        final prompt = _extractPrompt(params['input']);
        final token = ++activeToken;
        inTurn = true;
        unawaited(
          _runTurn(
            token,
            currentTurnId,
            prompt,
            send,
            () => activeToken == token,
            () => inTurn = false,
            approvalWaiters,
          ),
        );
      case 'turn/interrupt':
        respond(<String, Object?>{});
        if (inTurn) {
          activeToken++;
          inTurn = false;
          send({
            'method': 'turn/completed',
            'params': {
              'threadId': 'codex-thread-1',
              'turn': {
                'id': currentTurnId,
                'status': 'interrupted',
                'error': null,
                'items': <Object?>[],
              },
            },
          });
        }
    }
  }
}

String _extractPrompt(Object? input) {
  if (input is! List) return '';
  final parts = <String>[];
  for (final item in input) {
    if (item is Map && item['type'] == 'text' && item['text'] is String) {
      parts.add(item['text'] as String);
    }
  }
  return parts.join();
}

Future<void> _runTurn(
  int token,
  String turnId,
  String prompt,
  void Function(Map<String, Object?>) send,
  bool Function() alive,
  void Function() finish,
  Map<Object, Completer<Map<String, Object?>>> approvalWaiters,
) async {
  final slow = prompt.contains('slow');
  final approve = prompt.contains('approve');
  Future<void> pause() =>
      Future<void>.delayed(Duration(milliseconds: slow ? 120 : 5));
  void notify(String method, Map<String, Object?> params) {
    if (alive()) {
      send({
        'method': method,
        'params': {'threadId': 'codex-thread-1', 'turnId': turnId, ...params},
      });
    }
  }

  notify('turn/started', {
    'turn': {'id': turnId},
  });
  notify('item/reasoning/summaryTextDelta', {
    'itemId': 'r1',
    'summaryIndex': 0,
    'delta': '想一下。',
  });
  await pause();
  if (!alive()) return;

  String? askAnswer;
  if (prompt.contains('ask')) {
    const requestId = 600;
    final waiter = Completer<Map<String, Object?>>();
    approvalWaiters[requestId] = waiter;
    send({
      'id': requestId,
      'method': 'item/tool/requestUserInput',
      'params': {
        'threadId': 'codex-thread-1',
        'turnId': turnId,
        'itemId': 'ask-1',
        'questions': [
          {
            'id': 'q1',
            'header': '确认',
            'question': '继续吗？',
            'options': [
              {'label': '是', 'description': '继续执行'},
              {'label': '否', 'description': '停止执行'},
            ],
            'isOther': false,
            'isSecret': false,
          },
        ],
      },
    });
    final answer = await waiter.future.timeout(const Duration(seconds: 5));
    final answers = answer['answers'];
    if (answers is Map && answers['q1'] is Map) {
      final values = (answers['q1'] as Map)['answers'];
      if (values is List) askAnswer = values.join(',');
    }
    if (!alive()) return;
  }

  final command = approve ? 'rm -rf /tmp/x' : 'echo hi';
  String? decision;
  if (approve) {
    const requestId = 500;
    final waiter = Completer<Map<String, Object?>>();
    approvalWaiters[requestId] = waiter;
    send({
      'id': requestId,
      'method': 'item/commandExecution/requestApproval',
      'params': {
        'itemId': 'cmd-1',
        'command': command,
        'cwd': Directory.current.path,
        'reason': '需要确认',
        'threadId': 'codex-thread-1',
        'turnId': turnId,
        'startedAtMs': 0,
        'availableDecisions': ['accept', 'decline'],
      },
    });
    final answer = await waiter.future.timeout(const Duration(seconds: 5));
    decision = answer['decision'] as String?;
    if (!alive()) return;
  }

  notify('item/started', {
    'item': {
      'type': 'commandExecution',
      'id': 'cmd-1',
      'command': command,
      'cwd': Directory.current.path,
      'status': 'inProgress',
      'aggregatedOutput': null,
      'exitCode': null,
      'commandActions': <Object?>[],
    },
  });
  await pause();
  if (!alive()) return;
  notify('item/completed', {
    'item': {
      'type': 'commandExecution',
      'id': 'cmd-1',
      'command': command,
      'cwd': Directory.current.path,
      'status': 'completed',
      'aggregatedOutput': 'hi\n',
      'exitCode': 0,
      'commandActions': <Object?>[],
    },
  });
  await pause();
  if (!alive()) return;
  final fileChange = {
    'type': 'fileChange',
    'id': 'fc-1',
    'changes': [
      {
        'path': 'a.txt',
        'kind': {'type': 'update', 'move_path': null},
        'diff': '@@ -1 +1 @@\n-old\n+new',
      },
    ],
  };
  notify('item/started', {
    'item': {...fileChange, 'status': 'inProgress'},
  });
  notify('item/completed', {
    'item': {...fileChange, 'status': 'completed'},
  });
  await pause();
  if (!alive()) return;
  final notes = [
    if (decision != null) '审批=$decision',
    if (askAnswer != null) '回答=$askAnswer',
  ];
  final suffix = notes.isEmpty ? '' : '（${notes.join('，')}）';
  notify('item/agentMessage/delta', {'itemId': 'msg-1', 'delta': '你好，'});
  notify('item/agentMessage/delta', {
    'itemId': 'msg-1',
    'delta': 'Codex 回复：$prompt$suffix',
  });
  await pause();
  if (!alive()) return;
  finish();
  send({
    'method': 'turn/completed',
    'params': {
      'threadId': 'codex-thread-1',
      'turn': {
        'id': turnId,
        'status': 'completed',
        'error': null,
        'items': <Object?>[],
      },
    },
  });
}
