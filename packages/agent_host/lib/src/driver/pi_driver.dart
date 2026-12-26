import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

import 'driver.dart';
import 'executable.dart';
import 'tool_kind_guess.dart';

/// Pi 驱动：通过 `pi --mode rpc` 的行分隔 JSON 协议驱动一个长期运行的会话进程。
class PiDriver implements AgentDriver {
  const PiDriver({this.executable = 'pi', this.launchPrefix = const []});

  @override
  final String executable;

  /// 测试用：可执行文件之后追加的参数前缀（例如 dart 脚本路径）。
  final List<String> launchPrefix;

  @override
  String get id => 'pi';

  @override
  String get name => 'Pi';

  @override
  bool get isAvailable => findExecutable(executable) != null;

  @override
  Future<AgentSession> start({
    required String cwd,
    Map<String, String>? environment,
  }) async {
    final session = _PiSession(this, cwd, environment);
    await session.start();
    return session;
  }
}

class _PiSession implements AgentSession {
  _PiSession(this._driver, this._cwd, this._environment);

  final PiDriver _driver;
  final String _cwd;
  final Map<String, String>? _environment;
  Process? _process;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  final List<String> _stderrTail = [];
  final Map<String, Completer<Object?>> _pending = {};
  int _nextRequestId = 0;
  String? _sessionId;
  _PiTurn? _activeTurn;
  bool _disposed = false;

  @override
  String? get agentSessionId => _sessionId;

  Future<void> start() async {
    await Directory(_cwd).create(recursive: true);
    final executablePath =
        findExecutable(_driver.executable) ?? _driver.executable;
    final process = await Process.start(
      executablePath,
      [..._driver.launchPrefix, '--mode', 'rpc'],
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
    unawaited(process.exitCode.then(_handleExit));
    final state = await _request({'type': 'get_state'})
        .timeout(const Duration(seconds: 20));
    _sessionId = jsonStringOrNull(
      jsonValueMap(state, 'pi.get_state'),
      'sessionId',
    );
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
    final record = decoded.cast<String, Object?>();
    final type = record['type'];
    if (type == 'response') {
      final id = record['id'];
      if (id is! String) return;
      final completer = _pending.remove(id);
      if (completer == null || completer.isCompleted) return;
      if (record['success'] == true) {
        completer.complete(record['data']);
      } else {
        completer.completeError(
          StateError(record['error'] as String? ?? 'Pi command failed'),
        );
      }
      return;
    }
    if (type == 'extension_ui_request') {
      _handleUiRequest(record);
      return;
    }
    _handleEvent(record);
  }

  void _handleUiRequest(Map<String, Object?> request) {
    final method = request['method'];
    if (method == 'notify' ||
        method == 'setStatus' ||
        method == 'setWidget' ||
        method == 'setTitle' ||
        method == 'set_editor_text') {
      return;
    }
    final id = request['id'];
    if (id is! String) return;
    // 当前阶段不提供扩展对话框：统一按取消回答，避免 Pi 阻塞等待。
    _write({'type': 'extension_ui_response', 'id': id, 'cancelled': true});
  }

  void _handleEvent(Map<String, Object?> event) {
    final turn = _activeTurn;
    switch (event['type']) {
      case 'message_update':
        if (turn == null) return;
        final advance = event['assistantMessageEvent'];
        if (advance is! Map) return;
        final type = advance['type'];
        final delta = advance['delta'];
        if (delta is! String || delta.isEmpty) return;
        if (type == 'text_delta') {
          _emit(turn, DriverTextDelta(delta));
        } else if (type == 'thinking_delta') {
          _emit(turn, DriverThoughtDelta(delta));
        }
      case 'tool_execution_start':
        if (turn == null) return;
        final id = event['toolCallId'];
        if (id is! String) return;
        final name = event['toolName'] is String
            ? event['toolName'] as String
            : 'tool';
        final args = event['args'];
        _emit(
          turn,
          DriverToolStarted(
            id: id,
            title: name,
            toolKind: guessToolKind(name),
            rawInput: args == null ? null : jsonEncode(args),
          ),
        );
      case 'tool_execution_end':
        if (turn == null) return;
        final id = event['toolCallId'];
        if (id is! String) return;
        final failed = event['isError'] == true;
        final markdown = _toolResultMarkdown(event['result']);
        _emit(
          turn,
          DriverToolUpdated(
            id: id,
            status: failed ? ToolStatus.failed : ToolStatus.completed,
            content: [MarkdownToolContent(markdown: markdown)],
          ),
        );
      case 'message_end':
        if (turn == null) return;
        final message = event['message'];
        if (message is! Map) return;
        if (message['role'] == 'assistant' &&
            message['errorMessage'] is String &&
            (message['errorMessage'] as String).trim().isNotEmpty) {
          _emit(turn, DriverError(message['errorMessage'] as String));
        }
      case 'agent_settled':
        if (turn == null) return;
        _finishTurn(
          turn,
          event['aborted'] == true ? StopReason.cancelled : StopReason.endTurn,
        );
    }
  }

  String _toolResultMarkdown(Object? result) {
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

  Future<Object?> _request(Map<String, Object?> command) {
    final process = _process;
    if (process == null || _disposed) {
      return Future<Object?>.error(StateError('Pi process is not running'));
    }
    final id = 'k${++_nextRequestId}';
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _write({'id': id, ...command});
    return completer.future;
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

  void _emit(_PiTurn turn, DriverEvent event) {
    if (turn.closed) return;
    turn.controller.add(event);
  }

  void _finishTurn(_PiTurn turn, StopReason stopReason) {
    if (turn.closed) return;
    turn.closed = true;
    if (identical(_activeTurn, turn)) _activeTurn = null;
    turn.controller.add(DriverTurnEnded(stopReason: stopReason));
    unawaited(turn.controller.close());
  }

  @override
  Stream<DriverEvent> runTurn(AgentTurnInput input) {
    final controller = StreamController<DriverEvent>();
    final turn = _PiTurn(controller);
    _activeTurn = turn;
    controller.onCancel = () {
      if (identical(_activeTurn, turn)) _activeTurn = null;
    };
    unawaited(_sendPrompt(input.text, turn));
    return controller.stream;
  }

  Future<void> _sendPrompt(String text, _PiTurn turn) async {
    try {
      await _request({'type': 'prompt', 'message': text});
    } on Object catch (error) {
      if (turn.closed) return;
      _emit(turn, DriverError(formatPortErrorMessage(error)));
      _finishTurn(turn, StopReason.cancelled);
    }
  }

  @override
  Future<void> cancel() async {
    if (_process == null) return;
    try {
      await _request({'type': 'abort'}).timeout(const Duration(seconds: 5));
    } on Object {
      // 超时或进程已退出：由退出处理收尾。
    }
  }

  void _handleExit(int code) {
    _process = null;
    final reason = _stderrTail.isEmpty ? '' : ': ${_stderrTail.last}';
    final error = StateError('Pi process exited with code $code$reason');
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
  Future<void> respondPermission(
    String requestId,
    PermissionAnswer answer,
  ) async {}

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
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
        completer.completeError(StateError('Pi session disposed'));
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

class _PiTurn {
  _PiTurn(this.controller);

  final StreamController<DriverEvent> controller;
  bool closed = false;
}
