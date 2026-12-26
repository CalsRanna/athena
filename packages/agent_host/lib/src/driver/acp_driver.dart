import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

import 'driver.dart';
import 'executable.dart';

/// ACP（Agent Client Protocol）驱动：每行一条 JSON-RPC 2.0 消息，经标准输入输出通信。
///
/// 同一份实现用于 Antigravity（`agy acp`）、OpenCode（`opencode acp`）以及其它 ACP Agent。
/// 权限请求按「默认全权限」自动选择允许选项；其余 Agent 发起的请求回复不支持。
class AcpDriver implements AgentDriver {
  const AcpDriver({
    required this.id,
    required this.name,
    required this.executable,
    this.argsPrefix = const ['acp'],
    this.launchPrefix = const [],
  });

  @override
  final String id;

  @override
  final String name;

  @override
  final String executable;

  /// 可执行文件之后固定追加的参数（如 `acp`）。
  final List<String> argsPrefix;

  /// 测试用：可执行文件之后、[argsPrefix] 之前追加的参数前缀。
  final List<String> launchPrefix;

  @override
  bool get isAvailable => findExecutable(executable) != null;

  @override
  Future<AgentSession> start({
    required String cwd,
    Map<String, String>? environment,
  }) async {
    final session = _AcpSession(this, cwd, environment);
    await session.start();
    return session;
  }
}

class _AcpSession implements AgentSession {
  _AcpSession(this._driver, this._cwd, this._environment);

  final AcpDriver _driver;
  final String _cwd;
  final Map<String, String>? _environment;
  Process? _process;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  final List<String> _stderrTail = [];
  final Map<int, Completer<Object?>> _pending = {};
  int _nextRequestId = 0;
  int _nextPermissionSeq = 0;
  final Map<String, Object> _pendingPermissions = {};
  String? _sessionId;
  _AcpTurn? _activeTurn;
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
      [..._driver.launchPrefix, ..._driver.argsPrefix],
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
        'protocolVersion': 1,
        'clientCapabilities': <String, Object?>{},
      }).timeout(const Duration(seconds: 20));
      final result = await _request('session/new', {
        'cwd': _cwd,
        'mcpServers': <Object?>[],
      }).timeout(const Duration(seconds: 30));
      final sessionId = jsonStringOrNull(
        jsonValueMap(result, 'session/new'),
        'sessionId',
      );
      if (sessionId == null) {
        throw StateError('ACP session/new did not return a sessionId');
      }
      _sessionId = sessionId;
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

    if (method is String && id != null) {
      // Agent 发起的请求。
      _handleAgentRequest(id, method, _asMap(message['params']));
      return;
    }
    if (id is int && method == null) {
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
      _handleNotification(method, _asMap(message['params']));
    }
  }

  Map<String, Object?> _asMap(Object? value) =>
      value is Map ? value.cast<String, Object?>() : const {};

  void _handleAgentRequest(
    Object id,
    String method,
    Map<String, Object?> params,
  ) {
    if (method == 'session/request_permission') {
      _requestPermission(id, params);
      return;
    }
    _write({
      'jsonrpc': '2.0',
      'id': id,
      'error': {'code': -32601, 'message': 'Unsupported method: $method'},
    });
  }

  void _requestPermission(Object serverId, Map<String, Object?> params) {
    final turn = _activeTurn;
    if (turn == null || turn.closed) {
      _answerServerPermission(serverId, null);
      return;
    }
    final requestId = 'acp-${++_nextPermissionSeq}';
    _pendingPermissions[requestId] = serverId;
    final toolCall = _asMap(params['toolCall']);
    final toolId = toolCall['toolCallId'] is String
        ? toolCall['toolCallId'] as String
        : '';
    final title = toolCall['title'] is String
        ? toolCall['title'] as String
        : '需要授权';
    final options = <PermissionOption>[];
    final rawOptions = params['options'];
    if (rawOptions is List) {
      for (final raw in rawOptions) {
        if (raw is! Map) continue;
        final optionId = raw['optionId'];
        if (optionId is! String) continue;
        final name = raw['name'] is String ? raw['name'] as String : optionId;
        final kindName = raw['kind'];
        final kind = PermissionKind.values.firstWhere(
          (candidate) => candidate.wireName == kindName,
          orElse: () => PermissionKind.allowOnce,
        );
        options.add(PermissionOption(id: optionId, name: name, kind: kind));
      }
    }
    _emit(
      turn,
      DriverPermissionRequested(
        requestId: requestId,
        toolId: toolId,
        title: title,
        toolKind: _toolKind(toolCall['kind']),
        options: options,
      ),
    );
  }

  void _answerServerPermission(Object serverId, String? optionId) {
    _write({
      'jsonrpc': '2.0',
      'id': serverId,
      'result': {
        'outcome': optionId == null
            ? {'outcome': 'cancelled'}
            : {'outcome': 'selected', 'optionId': optionId},
      },
    });
  }

  void _cancelPendingPermissions() {
    if (_pendingPermissions.isEmpty) return;
    final ids = _pendingPermissions.values.toList(growable: false);
    _pendingPermissions.clear();
    for (final serverId in ids) {
      _answerServerPermission(serverId, null);
    }
  }

  @override
  Future<void> respondPermission(
    String requestId,
    PermissionAnswer answer,
  ) async {
    final serverId = _pendingPermissions.remove(requestId);
    if (serverId == null) return;
    _answerServerPermission(serverId, answer.optionId);
  }

  void _handleNotification(String method, Map<String, Object?> params) {
    if (method != 'session/update') return;
    final sessionId = params['sessionId'];
    if (sessionId is String && _sessionId != null && sessionId != _sessionId) {
      return;
    }
    final turn = _activeTurn;
    if (turn == null || turn.closed) return;
    final update = params['update'];
    if (update is! Map) return;
    final data = update.cast<String, Object?>();
    switch (data['sessionUpdate']) {
      case 'agent_message_chunk':
        final text = _contentText(data['content']);
        if (text != null && text.isNotEmpty) _emit(turn, DriverTextDelta(text));
      case 'agent_thought_chunk':
        final text = _contentText(data['content']);
        if (text != null && text.isNotEmpty) {
          _emit(turn, DriverThoughtDelta(text));
        }
      case 'tool_call':
        final id = data['toolCallId'];
        if (id is! String) return;
        final title = data['title'] is String
            ? data['title'] as String
            : 'tool';
        final kind = _toolKind(data['kind']);
        final rawInput = data['rawInput'];
        _emit(
          turn,
          DriverToolStarted(
            id: id,
            title: title,
            toolKind: kind,
            rawInput: rawInput == null ? null : jsonEncode(rawInput),
          ),
        );
        final status = _toolStatus(data['status']);
        if (status != null && status != ToolStatus.pending) {
          _emit(turn, DriverToolUpdated(id: id, status: status));
        }
      case 'tool_call_update':
        final id = data['toolCallId'];
        if (id is! String) return;
        final status = _toolStatus(data['status']);
        final content = _toolContent(data['content']);
        final title = data['title'] is String ? data['title'] as String : null;
        if (status == null && content == null && title == null) return;
        _emit(
          turn,
          DriverToolUpdated(
            id: id,
            status: status,
            content: content,
            title: title,
          ),
        );
      case 'plan':
        final entries = data['entries'];
        if (entries is! List) return;
        final items = <PlanItem>[];
        for (final entry in entries) {
          if (entry is! Map) continue;
          final content = entry['content'];
          if (content is! String) continue;
          items.add(
            PlanItem(
              content: content,
              priority: _planPriority(entry['priority']),
              status: _planStatus(entry['status']),
            ),
          );
        }
        if (items.isNotEmpty) _emit(turn, DriverPlanUpdated(items));
    }
  }

  String? _contentText(Object? content) {
    if (content is! Map) return null;
    if (content['type'] == 'text' && content['text'] is String) {
      return content['text'] as String;
    }
    return null;
  }

  List<ToolContent>? _toolContent(Object? content) {
    if (content is! List) return null;
    final items = <ToolContent>[];
    for (final item in content) {
      if (item is! Map) continue;
      switch (item['type']) {
        case 'content':
          final text = _contentText(item['content']);
          if (text != null) {
            items.add(MarkdownToolContent(markdown: text));
          }
        case 'diff':
          final path = item['path'];
          final newText = item['newText'];
          if (path is String && newText is String) {
            items.add(
              DiffToolContent(
                path: path,
                oldText: item['oldText'] is String
                    ? item['oldText'] as String
                    : null,
                newText: newText,
              ),
            );
          }
      }
    }
    return items;
  }

  ToolKind _toolKind(Object? value) {
    if (value is! String) return ToolKind.other;
    for (final kind in ToolKind.values) {
      if (kind.wireName == value) return kind;
    }
    return ToolKind.other;
  }

  ToolStatus? _toolStatus(Object? value) => switch (value) {
    'pending' => ToolStatus.pending,
    'in_progress' => ToolStatus.inProgress,
    'completed' => ToolStatus.completed,
    'failed' => ToolStatus.failed,
    'cancelled' => ToolStatus.cancelled,
    _ => null,
  };

  PlanPriority _planPriority(Object? value) => switch (value) {
    'high' => PlanPriority.high,
    'low' => PlanPriority.low,
    _ => PlanPriority.medium,
  };

  PlanStatus _planStatus(Object? value) => switch (value) {
    'in_progress' => PlanStatus.inProgress,
    'completed' => PlanStatus.completed,
    _ => PlanStatus.pending,
  };

  Future<Object?> _request(String method, Object? params) {
    final process = _process;
    if (process == null || _disposed) {
      return Future<Object?>.error(StateError('ACP process is not running'));
    }
    final id = ++_nextRequestId;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _write({'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params});
    return completer.future;
  }

  void _notify(String method, Object? params) {
    _write({'jsonrpc': '2.0', 'method': method, 'params': params});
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

  void _emit(_AcpTurn turn, DriverEvent event) {
    if (turn.closed) return;
    turn.controller.add(event);
  }

  void _finishTurn(_AcpTurn turn, StopReason stopReason) {
    if (turn.closed) return;
    turn.closed = true;
    if (identical(_activeTurn, turn)) _activeTurn = null;
    _cancelPendingPermissions();
    turn.controller.add(DriverTurnEnded(stopReason: stopReason));
    unawaited(turn.controller.close());
  }

  @override
  Stream<DriverEvent> runTurn(AgentTurnInput input) {
    final controller = StreamController<DriverEvent>();
    final turn = _AcpTurn(controller);
    _activeTurn = turn;
    controller.onCancel = () {
      if (identical(_activeTurn, turn)) _activeTurn = null;
    };
    unawaited(_beginTurn(input, turn));
    return controller.stream;
  }

  Future<void> _beginTurn(AgentTurnInput input, _AcpTurn turn) async {
    try {
      await _ensureReady();
      if (turn.closed) return;
      final prompt = <Map<String, Object?>>[];
      for (final content in input.content) {
        if (content is TextUserContent) {
          prompt.add({'type': 'text', 'text': content.text});
        }
      }
      if (prompt.isEmpty) {
        prompt.add({'type': 'text', 'text': input.text});
      }
      final result = await _request('session/prompt', {
        'sessionId': _sessionId,
        'prompt': prompt,
      });
      if (turn.closed) return;
      final stopReason = result is Map
          ? _stopReason(result['stopReason'])
          : StopReason.endTurn;
      _finishTurn(turn, stopReason);
    } on Object catch (error) {
      if (turn.closed) return;
      _emit(turn, DriverError(formatPortErrorMessage(error)));
      _finishTurn(turn, StopReason.cancelled);
    }
  }

  StopReason _stopReason(Object? value) => switch (value) {
    'cancelled' => StopReason.cancelled,
    'max_tokens' => StopReason.maxTokens,
    'max_turn_requests' => StopReason.maxTurnRequests,
    'refusal' => StopReason.refusal,
    _ => StopReason.endTurn,
  };

  @override
  Future<void> cancel() async {
    final sessionId = _sessionId;
    if (sessionId == null || _process == null) return;
    _notify('session/cancel', {'sessionId': sessionId});
  }

  void _handleExit(Process process, int code) {
    if (!identical(_process, process)) return;
    _process = null;
    _sessionId = null;
    _pendingPermissions.clear();
    final reason = _stderrTail.isEmpty ? '' : ': ${_stderrTail.last}';
    final error = StateError('ACP process exited with code $code$reason');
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
    _cancelPendingPermissions();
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
        completer.completeError(StateError('ACP session disposed'));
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

class _AcpTurn {
  _AcpTurn(this.controller);

  final StreamController<DriverEvent> controller;
  bool closed = false;
}
