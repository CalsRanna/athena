import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

import 'driver.dart';
import 'executable.dart';
import 'tool_kind_guess.dart';

/// Claude Code 驱动：用双向 stream-json 与一个长期运行的 `claude` 进程通信。
///
/// 进程按回合读写 NDJSON；取消时终止进程，下一次回合用 `--resume <session_id>`
/// 重新拉起并继续同一个会话。
class ClaudeDriver implements AgentDriver {
  const ClaudeDriver({
    this.executable = 'claude',
    this.launchPrefix = const [],
    this.mcpToolScript,
  });

  /// 内置工具 MCP 服务器脚本路径；设置后以 `--mcp-config` 提供给 Claude Code。
  final String? mcpToolScript;

  @override
  final String executable;

  /// 测试用：可执行文件之后追加的参数前缀（例如 dart 脚本路径）。
  final List<String> launchPrefix;

  @override
  String get id => 'claude-code';

  @override
  String get name => 'Claude Code';

  @override
  bool get isAvailable => findExecutable(executable) != null;

  @override
  Future<AgentSession> start({
    required String cwd,
    Map<String, String>? environment,
  }) async {
    final session = _ClaudeSession(this, cwd, environment);
    await session.start();
    return session;
  }
}

class _ClaudeSession implements AgentSession {
  _ClaudeSession(this._driver, this._cwd, this._environment);

  final ClaudeDriver _driver;
  final String _cwd;
  final Map<String, String>? _environment;
  Process? _process;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  final List<String> _stderrTail = [];
  String? _sessionId;
  _ClaudeTurn? _activeTurn;
  bool _disposed = false;
  bool _cancelling = false;
  String? _mcpConfigPath;
  final Map<String, _ClaudePendingPermission> _pendingPermissions = {};

  @override
  String? get agentSessionId => _sessionId;

  Future<void> start() async {
    await Directory(_cwd).create(recursive: true);
    final script = _driver.mcpToolScript;
    if (script != null) {
      final file = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'athena-mcp-$pid-${identityHashCode(this)}.json',
      );
      await file.writeAsString(
        jsonEncode({
          'mcpServers': {
            'athena': {
              'command': Platform.resolvedExecutable,
              'args': ['run', script],
            },
          },
        }),
      );
      _mcpConfigPath = file.path;
    }
    await _spawn();
  }

  Future<void> _spawn() async {
    final executablePath =
        findExecutable(_driver.executable) ?? _driver.executable;
    final args = [
      ..._driver.launchPrefix,
      '-p',
      '--output-format',
      'stream-json',
      '--input-format',
      'stream-json',
      '--verbose',
      '--include-partial-messages',
      '--permission-prompt-tool',
      'stdio',
      if (_mcpConfigPath != null) ...['--mcp-config', _mcpConfigPath!],
      if (_sessionId != null) ...['--resume', _sessionId!],
    ];
    final process = await Process.start(
      executablePath,
      args,
      workingDirectory: _cwd,
      environment: _environment,
    );
    _process = process;
    _cancelling = false;
    _stdoutSubscription = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_handleLine);
    _stderrSubscription = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_rememberStderr);
    unawaited(process.exitCode.then((code) => _handleExit(process, code)));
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
    _handleRecord(decoded.cast<String, Object?>());
  }

  void _handleRecord(Map<String, Object?> record) {
    final sid = record['session_id'];
    if (sid is String && sid.isNotEmpty) _sessionId = sid;

    final turn = _activeTurn;
    if (turn == null || turn.closed) return;

    switch (record['type']) {
      case 'stream_event':
        final event = record['event'];
        if (event is! Map) return;
        if (event['type'] != 'content_block_delta') return;
        final delta = event['delta'];
        if (delta is! Map) return;
        if (delta['type'] == 'text_delta' && delta['text'] is String) {
          _emit(turn, DriverTextDelta(delta['text'] as String));
        } else if (delta['type'] == 'thinking_delta' &&
            delta['thinking'] is String) {
          _emit(turn, DriverThoughtDelta(delta['thinking'] as String));
        }
      case 'assistant':
        final message = record['message'];
        if (message is! Map) return;
        final content = message['content'];
        if (content is! List) return;
        for (final block in content) {
          if (block is! Map || block['type'] != 'tool_use') continue;
          final id = block['id'];
          if (id is! String || !turn.seenToolIds.add(id)) continue;
          final name = block['name'] is String
              ? block['name'] as String
              : 'tool';
          final input = block['input'];
          _emit(
            turn,
            DriverToolStarted(
              id: id,
              title: name,
              toolKind: guessToolKind(name),
              rawInput: input == null ? null : jsonEncode(input),
            ),
          );
        }
      case 'user':
        final message = record['message'];
        if (message is! Map) return;
        final content = message['content'];
        if (content is! List) return;
        for (final block in content) {
          if (block is! Map || block['type'] != 'tool_result') continue;
          final toolUseId = block['tool_use_id'];
          if (toolUseId is! String) continue;
          final failed = block['is_error'] == true;
          _emit(
            turn,
            DriverToolUpdated(
              id: toolUseId,
              status: failed ? ToolStatus.failed : ToolStatus.completed,
              content: [
                MarkdownToolContent(
                  markdown: _toolResultMarkdown(block['content']),
                ),
              ],
            ),
          );
        }
      case 'result':
        final usage = _parseTurnUsage(record);
        if (usage != null) _emit(turn, DriverUsage(usage));
        final isError = record['is_error'] == true;
        if (isError) {
          final message = record['result'];
          final subtype = record['subtype'];
          _emit(
            turn,
            DriverError(
              message is String && message.trim().isNotEmpty
                  ? message
                  : 'Claude Code 回合失败：${subtype ?? 'unknown'}',
            ),
          );
        }
        _finishTurn(turn, StopReason.endTurn);
      case 'control_request':
        final requestId = record['request_id'];
        final request = record['request'];
        if (request is Map &&
            request['subtype'] == 'can_use_tool' &&
            requestId is String) {
          _requestPermission(requestId, request.cast<String, Object?>());
        } else {
          _write({
            'type': 'control_response',
            'response': {
              'subtype': 'error',
              'request_id': requestId,
              'error': 'Unsupported control request',
            },
          });
        }
    }
  }

  void _requestPermission(String requestId, Map<String, Object?> request) {
    final turn = _activeTurn;
    if (turn == null || turn.closed) {
      _denyPermission(requestId, null, '当前没有进行中的回合');
      return;
    }
    final toolName = request['tool_name'] is String
        ? request['tool_name'] as String
        : 'tool';
    final displayName = request['display_name'];
    final title = displayName is String && displayName.isNotEmpty
        ? displayName
        : toolName;
    final input = request['input'];
    final toolUseId = request['tool_use_id'] is String
        ? request['tool_use_id'] as String
        : '';
    final description = request['description'] is String
        ? request['description'] as String
        : null;
    final isQuestionTool = toolName == 'AskUserQuestion';
    final questions = isQuestionTool
        ? _parseQuestions(input)
        : const <PendingQuestion>[];
    _pendingPermissions[requestId] = _ClaudePendingPermission(
      input: input,
      isQuestionTool: isQuestionTool && questions.isNotEmpty,
      questions: questions,
    );
    _emit(
      turn,
      DriverPermissionRequested(
        requestId: requestId,
        toolId: toolUseId,
        title: isQuestionTool ? '需要你的回答' : title,
        toolKind: isQuestionTool ? ToolKind.think : guessToolKind(toolName),
        rawInput: isQuestionTool || input == null ? null : jsonEncode(input),
        reason: isQuestionTool ? null : description,
        questions: questions.isEmpty ? null : questions,
        options: isQuestionTool
            ? const []
            : const [
                PermissionOption(
                  id: 'allow',
                  name: '允许一次',
                  kind: PermissionKind.allowOnce,
                ),
                PermissionOption(
                  id: 'deny',
                  name: '拒绝',
                  kind: PermissionKind.rejectOnce,
                ),
              ],
      ),
    );
  }

  List<PendingQuestion> _parseQuestions(Object? input) {
    if (input is! Map) return const [];
    final raw = input['questions'];
    if (raw is! List) return const [];
    final result = <PendingQuestion>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final question = item['question'];
      if (question is! String || question.trim().isEmpty) continue;
      final options = <QuestionOption>[];
      final rawOptions = item['options'];
      if (rawOptions is List) {
        for (final rawOption in rawOptions) {
          if (rawOption is Map && rawOption['label'] is String) {
            final description = rawOption['description'];
            options.add(
              QuestionOption(
                label: rawOption['label'] as String,
                description: description is String ? description : null,
              ),
            );
          }
        }
      }
      final header = item['header'];
      result.add(
        PendingQuestion(
          header: header is String ? header : '',
          question: question,
          multiSelect: item['multiSelect'] == true,
          options: options,
          allowsText: true,
          secret: false,
        ),
      );
    }
    return result;
  }

  void _denyPermission(String requestId, String? note, String fallback) {
    _pendingPermissions.remove(requestId);
    _write({
      'type': 'control_response',
      'response': {
        'subtype': 'success',
        'request_id': requestId,
        'response': {
          'behavior': 'deny',
          'message': note != null && note.trim().isNotEmpty ? note : fallback,
        },
      },
    });
  }

  @override
  Future<void> respondPermission(
    String requestId,
    PermissionAnswer answer,
  ) async {
    final pending = _pendingPermissions.remove(requestId);
    if (pending == null) return;
    final answers = answer.answers;
    if (pending.isQuestionTool && answers != null) {
      final answerMap = <String, Object?>{};
      for (final item in answers) {
        if (item.question < 0 || item.question >= pending.questions.length) {
          continue;
        }
        final question = pending.questions[item.question];
        final labels = <String>[];
        for (final choice in item.choices) {
          if (choice >= 0 && choice < question.options.length) {
            labels.add(question.options[choice].label);
          }
        }
        final text = item.text?.trim();
        if (text != null && text.isNotEmpty) labels.add(text);
        answerMap[question.question] = labels.join(', ');
      }
      final updatedInput = pending.input is Map
          ? Map<String, Object?>.of(
              (pending.input! as Map).cast<String, Object?>(),
            )
          : <String, Object?>{};
      updatedInput['answers'] = answerMap;
      _write({
        'type': 'control_response',
        'response': {
          'subtype': 'success',
          'request_id': requestId,
          'response': {'behavior': 'allow', 'updatedInput': updatedInput},
        },
      });
      return;
    }
    if (answer.optionId == 'allow') {
      _write({
        'type': 'control_response',
        'response': {
          'subtype': 'success',
          'request_id': requestId,
          'response': {
            'behavior': 'allow',
            'updatedInput': pending.input ?? const <String, Object?>{},
          },
        },
      });
    } else {
      _pendingPermissions[requestId] = pending;
      _denyPermission(requestId, answer.note, '用户拒绝了该操作');
    }
  }

  String _toolResultMarkdown(Object? content) {
    if (content is String) return content;
    if (content is! List) return '';
    final parts = <String>[];
    for (final item in content) {
      if (item is Map && item['type'] == 'text' && item['text'] is String) {
        parts.add(item['text'] as String);
      }
    }
    return parts.join();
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

  void _emit(_ClaudeTurn turn, DriverEvent event) {
    if (turn.closed) return;
    turn.controller.add(event);
  }

  TurnUsage? _parseTurnUsage(JsonMap record) {
    final models = <TurnModelUsage>[];
    double? costUsd;
    final modelUsage = record['modelUsage'];
    if (modelUsage is Map) {
      for (final entry in modelUsage.entries) {
        final value = entry.value;
        if (value is! Map) continue;
        final map = value.cast<String, Object?>();
        final cost = map['costUSD'];
        models.add(
          TurnModelUsage(
            model: '${entry.key}',
            input: (map['inputTokens'] as num?)?.toInt() ?? 0,
            output: (map['outputTokens'] as num?)?.toInt() ?? 0,
            cacheRead: (map['cacheReadInputTokens'] as num?)?.toInt() ?? 0,
            cacheWrite: (map['cacheCreationInputTokens'] as num?)?.toInt() ?? 0,
            costUsd: cost is num ? cost.toDouble() : null,
          ),
        );
        if (cost is num) costUsd = (costUsd ?? 0) + cost.toDouble();
      }
    }
    if (models.isEmpty) {
      final usage = record['usage'];
      if (usage is! Map) return null;
      final map = usage.cast<String, Object?>();
      final model = record['model'] is String
          ? record['model'] as String
          : 'claude';
      final total = record['total_cost_usd'];
      models.add(
        TurnModelUsage(
          model: model,
          input: (map['input_tokens'] as num?)?.toInt() ?? 0,
          output: (map['output_tokens'] as num?)?.toInt() ?? 0,
          cacheRead: (map['cache_read_input_tokens'] as num?)?.toInt() ?? 0,
          cacheWrite:
              (map['cache_creation_input_tokens'] as num?)?.toInt() ?? 0,
          costUsd: total is num ? total.toDouble() : null,
        ),
      );
    }
    final total = record['total_cost_usd'];
    if (total is num) costUsd = total.toDouble();
    return TurnUsage(models: models, costUsd: costUsd);
  }

  void _finishTurn(_ClaudeTurn turn, StopReason stopReason) {
    if (turn.closed) return;
    turn.closed = true;
    if (identical(_activeTurn, turn)) _activeTurn = null;
    _pendingPermissions.clear();
    turn.controller.add(DriverTurnEnded(stopReason: stopReason));
    unawaited(turn.controller.close());
  }

  @override
  Stream<DriverEvent> runTurn(AgentTurnInput input) {
    final controller = StreamController<DriverEvent>();
    final turn = _ClaudeTurn(controller);
    _activeTurn = turn;
    controller.onCancel = () {
      if (identical(_activeTurn, turn)) _activeTurn = null;
    };
    unawaited(_beginTurn(input, turn));
    return controller.stream;
  }

  Future<void> _beginTurn(AgentTurnInput input, _ClaudeTurn turn) async {
    if (_process == null) {
      try {
        await _spawn();
      } on Object catch (error) {
        if (turn.closed) return;
        _emit(turn, DriverError(formatPortErrorMessage(error)));
        _finishTurn(turn, StopReason.cancelled);
        return;
      }
    }
    if (turn.closed) return;
    final parts = <Map<String, Object?>>[];
    for (final content in input.content) {
      if (content is TextUserContent) {
        parts.add({'type': 'text', 'text': content.text});
      }
    }
    if (parts.isEmpty) {
      parts.add({'type': 'text', 'text': input.text});
    }
    _write({
      'type': 'user',
      'message': {'role': 'user', 'content': parts},
    });
  }

  @override
  Future<void> cancel() async {
    final process = _process;
    if (process == null) return;
    _cancelling = true;
    process.kill(ProcessSignal.sigterm);
  }

  void _handleExit(Process process, int code) {
    if (!identical(_process, process)) return;
    _process = null;
    _pendingPermissions.clear();
    final turn = _activeTurn;
    if (_cancelling) {
      _cancelling = false;
      if (turn != null && !turn.closed) {
        _finishTurn(turn, StopReason.cancelled);
      }
      return;
    }
    if (_disposed) return;
    final reason = _stderrTail.isEmpty ? '' : ': ${_stderrTail.last}';
    final message = 'Claude Code 进程已退出（code $code）$reason';
    if (turn != null && !turn.closed) {
      _emit(turn, DriverError(message));
      _finishTurn(turn, StopReason.cancelled);
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _pendingPermissions.clear();
    final turn = _activeTurn;
    if (turn != null && !turn.closed) {
      turn.closed = true;
      _activeTurn = null;
      await turn.controller.close();
    }
    final process = _process;
    _process = null;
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

class _ClaudeTurn {
  _ClaudeTurn(this.controller);

  final StreamController<DriverEvent> controller;
  bool closed = false;
  final Set<String> seenToolIds = {};
}

class _ClaudePendingPermission {
  _ClaudePendingPermission({
    required this.input,
    required this.isQuestionTool,
    required this.questions,
  });

  final Object? input;
  final bool isQuestionTool;
  final List<PendingQuestion> questions;
}
