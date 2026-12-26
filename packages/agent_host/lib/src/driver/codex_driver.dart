import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

import 'driver.dart';
import 'executable.dart';
import 'tool_kind_guess.dart';

/// Codex 驱动：通过 `codex app-server` 的 JSON-RPC（每行一条消息）驱动一个会话。
///
/// 启动时 `initialize` → `thread/start`，每个回合发 `turn/start`；取消时发
/// `turn/interrupt`。线程以 ephemeral 方式创建，不写入用户的历史记录。
class CodexDriver implements AgentDriver {
  const CodexDriver({this.executable = 'codex', this.launchPrefix = const []});

  @override
  final String executable;

  /// 测试用：可执行文件之后追加的参数前缀（例如 dart 脚本路径）。
  final List<String> launchPrefix;

  @override
  String get id => 'codex';

  @override
  String get name => 'Codex';

  @override
  bool get isAvailable => findExecutable(executable) != null;

  @override
  Future<AgentSession> start({
    required String cwd,
    Map<String, String>? environment,
  }) async {
    final session = _CodexSession(this, cwd, environment);
    await session.start();
    return session;
  }
}

class _CodexSession implements AgentSession {
  _CodexSession(this._driver, this._cwd, this._environment);

  final CodexDriver _driver;
  final String _cwd;
  final Map<String, String>? _environment;
  Process? _process;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  final List<String> _stderrTail = [];
  final Map<int, Completer<Object?>> _pending = {};
  int _nextRequestId = 0;
  int _nextPermissionSeq = 0;
  final Map<String, _CodexPendingPermission> _pendingPermissions = {};
  final Map<String, _CodexQuestionRequest> _pendingQuestions = {};
  String? _sessionId;
  _CodexTurn? _activeTurn;
  bool _disposed = false;

  @override
  String? get agentSessionId => _sessionId;

  Future<void> start() async {
    await _ensureReady();
  }

  Future<void> _ensureReady() async {
    if (_process != null && _sessionId != null) return;
    await Directory(_cwd).create(recursive: true);
    final executablePath =
        findExecutable(_driver.executable) ?? _driver.executable;
    final process = await Process.start(
      executablePath,
      [..._driver.launchPrefix, 'app-server'],
      workingDirectory: _cwd,
      environment: _environment,
    );
    _process = process;
    _stdoutSubscription = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_handleLine);
    _stderrSubscription = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_rememberStderr);
    unawaited(process.exitCode.then((code) => _handleExit(process, code)));

    try {
      await _request('initialize', {
        'clientInfo': {'name': 'athena', 'title': 'Athena', 'version': '0.1.0'},
        'capabilities': {'experimentalApi': true},
      }).timeout(const Duration(seconds: 20));
      _notify('initialized', {});
      final result = await _request('thread/start', {
        'cwd': _cwd,
        'approvalPolicy': 'on-request',
        'sandbox': 'workspace-write',
        'ephemeral': true,
      }).timeout(const Duration(seconds: 20));
      final thread = jsonMap(jsonValueMap(result, 'thread/start'), 'thread');
      _sessionId = jsonString(thread, 'id');
    } on Object {
      process.kill(ProcessSignal.sigterm);
      rethrow;
    }
  }

  void _rememberStderr(String line) {
    if (line.trim().isEmpty) return;
    _stderrTail.add(line);
    if (_stderrTail.length > 20) _stderrTail.removeAt(0);
  }

  void _handleLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;
    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException {
      return;
    }
    if (decoded is! Map) return;
    final message = decoded.cast<String, Object?>();
    final id = message['id'];
    final method = message['method'];
    if (id != null && method is String) {
      final params = message['params'];
      _handleServerRequest(
        id,
        method,
        params is Map ? params.cast<String, Object?>() : const {},
      );
      return;
    }
    if (id != null) {
      if (id is! int) return;
      final completer = _pending.remove(id);
      if (completer == null || completer.isCompleted) return;
      final error = message['error'];
      if (error is Map) {
        final code = error['code'];
        final text = error['message'];
        completer.completeError(
          StateError('$text${code == null ? '' : ' (code $code)'}'),
        );
      } else {
        completer.complete(message['result']);
      }
      return;
    }
    if (method is String) {
      final params = message['params'];
      _handleNotification(
        method,
        params is Map ? params.cast<String, Object?>() : const {},
      );
    }
  }

  void _handleServerRequest(
    Object id,
    String method,
    Map<String, Object?> params,
  ) {
    if (method == 'item/commandExecution/requestApproval' ||
        method == 'item/fileChange/requestApproval') {
      _requestApproval(id, method, params);
      return;
    }
    if (method == 'item/tool/requestUserInput') {
      _requestUserInput(id, params);
      return;
    }
    _write({
      'id': id,
      'error': {'code': -32601, 'message': 'Unsupported method: $method'},
    });
  }

  void _requestApproval(
    Object serverId,
    String method,
    Map<String, Object?> params,
  ) {
    final turn = _activeTurn;
    if (turn == null || turn.closed) {
      _write({
        'id': serverId,
        'result': {'decision': 'cancel'},
      });
      return;
    }
    final requestId = 'codex-${++_nextPermissionSeq}';
    final itemId = params['itemId'] is String ? params['itemId'] as String : '';
    final isCommand = method == 'item/commandExecution/requestApproval';
    final command = params['command'] is String
        ? params['command'] as String
        : null;
    final reason = params['reason'] is String
        ? params['reason'] as String
        : null;
    final available = _availableDecisions(params['availableDecisions']);
    final decisions = available.isEmpty
        ? const ['accept', 'acceptForSession', 'decline', 'cancel']
        : available;
    final options = <PermissionOption>[];
    for (final decision in decisions) {
      final option = _decisionOption(decision);
      if (option != null) options.add(option);
    }
    if (options.isEmpty) {
      options.addAll(const [
        PermissionOption(
          id: 'accept',
          name: '允许',
          kind: PermissionKind.allowOnce,
        ),
        PermissionOption(
          id: 'decline',
          name: '拒绝',
          kind: PermissionKind.rejectOnce,
        ),
      ]);
    }
    _pendingPermissions[requestId] = _CodexPendingPermission(
      serverId: serverId,
    );
    _emit(
      turn,
      DriverPermissionRequested(
        requestId: requestId,
        toolId: itemId,
        title: isCommand
            ? (command == null || command.trim().isEmpty
                  ? '执行命令'
                  : _firstLine(command))
            : '修改文件',
        toolKind: isCommand ? ToolKind.execute : ToolKind.edit,
        rawInput: isCommand ? command : reason,
        reason: reason,
        options: options,
      ),
    );
  }

  void _requestUserInput(Object serverId, Map<String, Object?> params) {
    final turn = _activeTurn;
    if (turn == null || turn.closed) {
      _write({
        'id': serverId,
        'result': {'answers': <String, Object?>{}},
      });
      return;
    }
    final requestId = 'codex-q-${++_nextPermissionSeq}';
    final itemId = params['itemId'] is String ? params['itemId'] as String : '';
    final questions = <PendingQuestion>[];
    final meta = <_CodexQuestionMeta>[];
    final rawQuestions = params['questions'];
    if (rawQuestions is List) {
      for (final raw in rawQuestions) {
        if (raw is! Map) continue;
        final id = raw['id'];
        final question = raw['question'];
        if (id is! String || question is! String) continue;
        final header = raw['header'];
        final options = <QuestionOption>[];
        final labels = <String>[];
        final rawOptions = raw['options'];
        if (rawOptions is List) {
          for (final rawOption in rawOptions) {
            if (rawOption is Map && rawOption['label'] is String) {
              final label = rawOption['label'] as String;
              labels.add(label);
              final description = rawOption['description'];
              options.add(
                QuestionOption(
                  label: label,
                  description: description is String ? description : null,
                ),
              );
            }
          }
        }
        questions.add(
          PendingQuestion(
            header: header is String ? header : '',
            question: question,
            multiSelect: false,
            options: options,
            allowsText: raw['isOther'] == true || options.isEmpty,
            secret: raw['isSecret'] == true,
          ),
        );
        meta.add(_CodexQuestionMeta(id: id, optionLabels: labels));
      }
    }
    if (questions.isEmpty) {
      _write({
        'id': serverId,
        'result': {'answers': <String, Object?>{}},
      });
      return;
    }
    _pendingQuestions[requestId] = _CodexQuestionRequest(
      serverId: serverId,
      questions: meta,
    );
    _emit(
      turn,
      DriverPermissionRequested(
        requestId: requestId,
        toolId: itemId,
        title: '需要你的回答',
        toolKind: ToolKind.think,
        questions: questions,
        options: const [],
      ),
    );
  }

  List<String> _availableDecisions(Object? raw) {
    if (raw is! List) return const [];
    const known = {'accept', 'acceptForSession', 'decline', 'cancel'};
    return [
      for (final item in raw)
        if (item is String && known.contains(item)) item,
    ];
  }

  PermissionOption? _decisionOption(String decision) => switch (decision) {
    'accept' => const PermissionOption(
      id: 'accept',
      name: '允许',
      kind: PermissionKind.allowOnce,
    ),
    'acceptForSession' => const PermissionOption(
      id: 'acceptForSession',
      name: '本次会话允许',
      kind: PermissionKind.allowAlways,
    ),
    'decline' => const PermissionOption(
      id: 'decline',
      name: '拒绝',
      kind: PermissionKind.rejectOnce,
    ),
    'cancel' => const PermissionOption(
      id: 'cancel',
      name: '取消回合',
      kind: PermissionKind.rejectAlways,
    ),
    _ => null,
  };

  void _clearPendingPermissions({String? decision}) {
    final pending = _pendingPermissions.values.toList(growable: false);
    _pendingPermissions.clear();
    final questions = _pendingQuestions.values.toList(growable: false);
    _pendingQuestions.clear();
    if (decision != null) {
      for (final item in pending) {
        _write({
          'id': item.serverId,
          'result': {'decision': decision},
        });
      }
    }
    for (final item in questions) {
      _write({
        'id': item.serverId,
        'result': {'answers': <String, Object?>{}},
      });
    }
  }

  @override
  Future<void> respondPermission(
    String requestId,
    PermissionAnswer answer,
  ) async {
    final questionRequest = _pendingQuestions.remove(requestId);
    if (questionRequest != null) {
      final answersMap = <String, Object?>{};
      for (final item in answer.answers ?? const <QuestionAnswer>[]) {
        if (item.question < 0 ||
            item.question >= questionRequest.questions.length) {
          continue;
        }
        final meta = questionRequest.questions[item.question];
        final values = <String>[];
        for (final choice in item.choices) {
          if (choice >= 0 && choice < meta.optionLabels.length) {
            values.add(meta.optionLabels[choice]);
          }
        }
        final text = item.text?.trim();
        if (text != null && text.isNotEmpty) values.add(text);
        answersMap[meta.id] = {'answers': values};
      }
      _write({
        'id': questionRequest.serverId,
        'result': {'answers': answersMap},
      });
      return;
    }
    final pending = _pendingPermissions.remove(requestId);
    if (pending == null) return;
    final decision = switch (answer.optionId) {
      'accept' ||
      'acceptForSession' ||
      'decline' ||
      'cancel' => answer.optionId!,
      _ => 'decline',
    };
    _write({
      'id': pending.serverId,
      'result': {'decision': decision},
    });
  }

  void _handleNotification(String method, Map<String, Object?> params) {
    final threadId = params['threadId'];
    if (threadId is String && _sessionId != null && threadId != _sessionId) {
      return;
    }
    final turn = _activeTurn;
    if (turn == null || turn.closed) return;

    switch (method) {
      case 'turn/started':
        final started = params['turn'];
        if (started is Map && started['id'] is String) {
          turn.turnId ??= started['id'] as String;
        }
      case 'item/agentMessage/delta':
        final delta = params['delta'];
        if (delta is String && delta.isNotEmpty) {
          _emit(turn, DriverTextDelta(delta));
        }
      case 'item/reasoning/summaryTextDelta':
      case 'item/reasoning/textDelta':
        final delta = params['delta'];
        if (delta is String && delta.isNotEmpty) {
          _emit(turn, DriverThoughtDelta(delta));
        }
      case 'item/started':
        final item = params['item'];
        if (item is Map) _handleItemStarted(turn, item.cast<String, Object?>());
      case 'item/completed':
        final item = params['item'];
        if (item is Map) {
          _handleItemCompleted(turn, item.cast<String, Object?>());
        }
      case 'turn/completed':
        final completed = params['turn'];
        if (completed is! Map) return;
        final status = completed['status'];
        if (status == 'failed') {
          final error = completed['error'];
          if (error is Map && error['message'] is String) {
            _emit(turn, DriverError(error['message'] as String));
          }
        }
        _finishTurn(
          turn,
          status == 'interrupted' ? StopReason.cancelled : StopReason.endTurn,
        );
    }
  }

  void _handleItemStarted(_CodexTurn turn, Map<String, Object?> item) {
    final id = item['id'];
    if (id is! String) return;
    switch (item['type']) {
      case 'commandExecution':
        final command = item['command'] is String
            ? item['command'] as String
            : 'Command';
        _emit(
          turn,
          DriverToolStarted(
            id: id,
            title: _firstLine(command),
            toolKind: ToolKind.execute,
            rawInput: command,
          ),
        );
      case 'fileChange':
        final paths = _fileChangePaths(item['changes']);
        _emit(
          turn,
          DriverToolStarted(
            id: id,
            title: paths.isEmpty ? '修改文件' : '修改 ${paths.first}',
            toolKind: ToolKind.edit,
            rawInput: paths.join('\n'),
          ),
        );
      case 'mcpToolCall':
        final server = item['server'] is String ? item['server'] as String : '';
        final tool = item['tool'] is String ? item['tool'] as String : 'tool';
        final arguments = item['arguments'];
        _emit(
          turn,
          DriverToolStarted(
            id: id,
            title: server.isEmpty ? tool : '$server/$tool',
            toolKind: guessToolKind(tool),
            rawInput: arguments == null ? null : jsonEncode(arguments),
          ),
        );
      case 'webSearch':
        final query = item['query'];
        _emit(
          turn,
          DriverToolStarted(
            id: id,
            title: 'Web Search',
            toolKind: ToolKind.fetch,
            rawInput: query is String ? query : null,
          ),
        );
    }
  }

  void _handleItemCompleted(_CodexTurn turn, Map<String, Object?> item) {
    final id = item['id'];
    if (id is! String) return;
    switch (item['type']) {
      case 'commandExecution':
        final status = _toolStatus(item['status']);
        if (status == null) return;
        final output = item['aggregatedOutput'];
        _emit(
          turn,
          DriverToolUpdated(
            id: id,
            status: status,
            content: [
              MarkdownToolContent(markdown: output is String ? output : ''),
            ],
          ),
        );
      case 'fileChange':
        final status = _toolStatus(item['status']);
        if (status == null) return;
        _emit(
          turn,
          DriverToolUpdated(
            id: id,
            status: status,
            content: [
              MarkdownToolContent(
                markdown: _fileChangeMarkdown(item['changes']),
              ),
            ],
          ),
        );
      case 'mcpToolCall':
        final status = _toolStatus(item['status']);
        if (status == null) return;
        final error = item['error'];
        final markdown = error is Map && error['message'] is String
            ? error['message'] as String
            : _mcpResultMarkdown(item['result']);
        _emit(
          turn,
          DriverToolUpdated(
            id: id,
            status: status,
            content: [MarkdownToolContent(markdown: markdown)],
          ),
        );
      case 'webSearch':
        _emit(turn, DriverToolUpdated(id: id, status: ToolStatus.completed));
    }
  }

  ToolStatus? _toolStatus(Object? value) => switch (value) {
    'completed' => ToolStatus.completed,
    'failed' || 'declined' => ToolStatus.failed,
    'inProgress' => ToolStatus.inProgress,
    _ => null,
  };

  List<String> _fileChangePaths(Object? changes) {
    if (changes is! List) return const [];
    return [
      for (final change in changes)
        if (change is Map && change['path'] is String) change['path'] as String,
    ];
  }

  String _fileChangeMarkdown(Object? changes) {
    if (changes is! List) return '';
    final parts = <String>[];
    for (final change in changes) {
      if (change is! Map) continue;
      final path = change['path'];
      final diff = change['diff'];
      final buffer = StringBuffer();
      if (path is String) buffer.writeln(path);
      if (diff is String && diff.isNotEmpty) buffer.write(diff);
      if (buffer.isNotEmpty) parts.add(buffer.toString().trimRight());
    }
    return parts.join('\n\n');
  }

  String _mcpResultMarkdown(Object? result) {
    if (result is! Map) return '';
    final content = result['content'];
    if (content is! List) return '';
    final parts = <String>[];
    for (final item in content) {
      if (item is Map && item['type'] == 'text' && item['text'] is String) {
        parts.add(item['text'] as String);
      }
    }
    return parts.join();
  }

  String _firstLine(String text) {
    final trimmed = text.trim();
    final newline = trimmed.indexOf('\n');
    final first = newline < 0 ? trimmed : trimmed.substring(0, newline);
    return first.length <= 60 ? first : '${first.substring(0, 60)}…';
  }

  Future<Object?> _request(String method, Object? params) {
    final process = _process;
    if (process == null || _disposed) {
      return Future<Object?>.error(
        StateError('Codex app-server is not running'),
      );
    }
    final id = ++_nextRequestId;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _write({'id': id, 'method': method, 'params': params});
    return completer.future;
  }

  void _notify(String method, Object? params) {
    _write({'method': method, 'params': params});
  }

  void _write(Map<String, Object?> record) {
    final process = _process;
    if (process == null) return;
    try {
      process.stdin.writeln(jsonEncode(record));
    } on Object {
      // 管道已关闭，由退出处理统一收尾。
    }
  }

  void _emit(_CodexTurn turn, DriverEvent event) {
    if (turn.closed) return;
    turn.controller.add(event);
  }

  void _finishTurn(_CodexTurn turn, StopReason stopReason) {
    if (turn.closed) return;
    turn.closed = true;
    if (identical(_activeTurn, turn)) _activeTurn = null;
    _clearPendingPermissions(decision: 'cancel');
    turn.controller.add(DriverTurnEnded(stopReason: stopReason));
    unawaited(turn.controller.close());
  }

  @override
  Stream<DriverEvent> runTurn(AgentTurnInput input) {
    final controller = StreamController<DriverEvent>();
    final turn = _CodexTurn();
    turn.controller = controller;
    _activeTurn = turn;
    controller.onCancel = () {
      if (identical(_activeTurn, turn)) _activeTurn = null;
    };
    unawaited(_beginTurn(input, turn));
    return controller.stream;
  }

  Future<void> _beginTurn(AgentTurnInput input, _CodexTurn turn) async {
    try {
      await _ensureReady();
      if (turn.closed) return;
      final result = await _request('turn/start', {
        'threadId': _sessionId,
        'input': [
          {'type': 'text', 'text': input.text, 'text_elements': <Object?>[]},
        ],
      }).timeout(const Duration(seconds: 60));
      final resultMap = result is Map ? result : null;
      final turnMap = resultMap?['turn'];
      if (turnMap is Map && turnMap['id'] is String) {
        turn.turnId ??= turnMap['id'] as String;
      }
    } on Object catch (error) {
      if (turn.closed) return;
      _emit(turn, DriverError(formatPortErrorMessage(error)));
      _finishTurn(turn, StopReason.cancelled);
    }
  }

  @override
  Future<void> cancel() async {
    final threadId = _sessionId;
    final turn = _activeTurn;
    final turnId = turn?.turnId;
    if (threadId == null || turnId == null) return;
    try {
      await _request('turn/interrupt', {
        'threadId': threadId,
        'turnId': turnId,
      }).timeout(const Duration(seconds: 5));
    } on Object {
      // 忽略中断失败，等待 turn/completed 或进程退出。
    }
  }

  void _handleExit(Process process, int code) {
    if (!identical(_process, process)) return;
    _process = null;
    _sessionId = null;
    _clearPendingPermissions();
    final reason = _stderrTail.isEmpty ? '' : ': ${_stderrTail.last}';
    final error = StateError('Codex process exited with code $code$reason');
    final pending = _pending.values.toList(growable: false);
    _pending.clear();
    for (final completer in pending) {
      if (!completer.isCompleted) completer.completeError(error);
    }
    final turn = _activeTurn;
    if (turn != null && !turn.closed && !_disposed) {
      _emit(turn, DriverError(error.message));
      _finishTurn(turn, StopReason.cancelled);
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _clearPendingPermissions();
    final turn = _activeTurn;
    if (turn != null && !turn.closed) {
      turn.closed = true;
      _activeTurn = null;
      await turn.controller.close();
    }
    final process = _process;
    _process = null;
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Codex session disposed'));
      }
    }
    _pending.clear();
    try {
      await process?.stdin.close();
    } on Object {
      // 忽略。
    }
    process?.kill(ProcessSignal.sigterm);
    await _stdoutSubscription?.cancel();
    await _stderrSubscription?.cancel();
  }
}

class _CodexTurn {
  late StreamController<DriverEvent> controller;
  bool closed = false;
  String? turnId;
}

class _CodexPendingPermission {
  _CodexPendingPermission({required this.serverId});

  final Object serverId;
}

class _CodexQuestionRequest {
  _CodexQuestionRequest({required this.serverId, required this.questions});

  final Object serverId;
  final List<_CodexQuestionMeta> questions;
}

class _CodexQuestionMeta {
  _CodexQuestionMeta({required this.id, required this.optionLabels});

  final String id;
  final List<String> optionLabels;
}
