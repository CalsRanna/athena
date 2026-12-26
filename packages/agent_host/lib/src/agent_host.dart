import 'dart:async';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

import 'driver/driver.dart';
import 'driver/drivers.dart';
import 'workspace_files.dart';
import 'workspace_git.dart';
import 'worktree.dart';

export 'driver/driver.dart';
export 'driver/drivers.dart';
export 'driver/executable.dart';
export 'driver/fake_driver.dart';

/// agent host 方法失败时抛出的错误，daemon 会将其映射为 `PortErrorResponse`。
class HostException implements Exception {
  const HostException(this.code, this.message);

  final PortErrorCode code;
  final String message;

  @override
  String toString() => 'HostException(${code.wireName}): $message';
}

/// agent host：内存会话 + 可插拔 Agent 驱动。
///
/// 每个会话绑定一个 [AgentDriver]；驱动把流式事件交给 host，host 映射成线程条目与补丁。
class AgentHost {
  AgentHost({
    Map<String, AgentDriver>? drivers,
    int Function()? now,
    WorktreeManager? worktreeManager,
    List<String> Function()? instructionsProvider,
    Map<String, String> Function()? environmentProvider,
  }) : _drivers = {
         for (final driver in defaultDrivers()) driver.id: driver,
         ...?drivers,
       },
       _now = now ?? (() => DateTime.now().millisecondsSinceEpoch),
       _worktrees = worktreeManager ?? WorktreeManager(),
       // ignore: prefer_initializing_formals
       _instructionsProvider = instructionsProvider,
       // ignore: prefer_initializing_formals
       _environmentProvider = environmentProvider;

  final Map<String, AgentDriver> _drivers;
  final int Function() _now;
  final WorktreeManager _worktrees;

  /// 启用的插件与 Skills 注入的回合附加说明。
  final List<String> Function()? _instructionsProvider;

  /// 启用的插件注入的 Agent 进程环境变量。
  final Map<String, String> Function()? _environmentProvider;
  final String _epoch =
      'epoch-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
  final StreamController<HostEvent> _events =
      StreamController<HostEvent>.broadcast();
  final Map<String, _SessionState> _sessions = {};
  int _nextSessionNumber = 0;
  bool _closed = false;

  /// 推送给客户端的事件流；每个连接都可以订阅。
  Stream<HostEvent> get events => _events.stream;

  String get epoch => _epoch;

  /// 已注册的 Agent 目录（含本机可执行文件检测结果）。
  List<AgentInfo> listAgents() => [
    for (final driver in _drivers.values)
      AgentInfo(
        id: driver.id,
        name: driver.name,
        available: driver.isAvailable,
        executable: driver.executable,
      ),
  ];

  List<SessionSummary> listSessions({
    String? projectPath,
    bool excludeArchived = false,
  }) => [
    for (final session in _sessions.values)
      if ((projectPath == null || session.projectPath == projectPath) &&
          (!excludeArchived || session.archivedAt == null))
        _summaryOf(session),
  ];

  /// 创建会话并启动对应的 Agent 驱动；带 [SessionsCreateParams.prompt] 时随后启动首回合。
  Future<SessionSummary> createSession(SessionsCreateParams params) async {
    final driver = _drivers[params.agentId];
    if (driver == null) {
      throw HostException(
        PortErrorCode.invalidParams,
        'Unknown agent: ${params.agentId}',
      );
    }
    final session = await _spawnSession(
      driver: driver,
      agentId: params.agentId,
      projectPath: params.projectPath,
      title: params.title,
      parentId: params.parentId,
      origin: SessionOrigin.user,
    );

    // 带 parentId 的会话作为子会话挂到父会话线程里。
    final parentId = params.parentId;
    if (parentId != null) {
      final parent = _sessions[parentId];
      if (parent != null) _attachSubagent(parent, session.id);
    }

    _scheduleInitialPrompt(session, params.prompt);
    return _summaryOf(session);
  }

  /// 从已有会话分叉出一个新会话，继承线程记录并绑定新的 Agent 会话。
  Future<SessionSummary> forkSession(SessionsForkParams params) async {
    final source = _requireSession(params.sessionId);
    final driver = _drivers[source.agentId];
    if (driver == null) {
      throw HostException(
        PortErrorCode.invalidParams,
        'Unknown agent: ${source.agentId}',
      );
    }
    return _branchSession(
      source,
      driver: driver,
      agentId: source.agentId,
      title: params.title ?? source.title,
      prompt: params.prompt,
    );
  }

  /// 把会话交接给另一个 Agent：新会话使用目标 Agent 并继承线程记录。
  Future<SessionSummary> handoffSession(SessionsHandoffParams params) async {
    final source = _requireSession(params.sessionId);
    final driver = _drivers[params.agentId];
    if (driver == null) {
      throw HostException(
        PortErrorCode.invalidParams,
        'Unknown agent: ${params.agentId}',
      );
    }
    if (params.agentId == source.agentId) {
      throw HostException(
        PortErrorCode.invalidParams,
        'Session is already handled by ${params.agentId}',
      );
    }
    return _branchSession(
      source,
      driver: driver,
      agentId: params.agentId,
      title: source.title,
      prompt: params.prompt,
    );
  }

  Future<SessionSummary> _branchSession(
    _SessionState source, {
    required AgentDriver driver,
    required String agentId,
    required String? title,
    required List<UserContent>? prompt,
  }) async {
    final session = await _spawnSession(
      driver: driver,
      agentId: agentId,
      projectPath: source.scratch ? null : source.projectPath,
      title: title,
      parentId: source.id,
      origin: SessionOrigin.user,
    );
    final copied = List<ThreadEntry>.of(source.entries);
    session.entries.addAll(copied);
    session
      .._entryNumber = source._entryNumber
      ..updatedAt = _now();
    if (copied.isNotEmpty) {
      _emitPatchBatch(session, [
        const ThreadResetPatch(),
        for (final entry in copied) EntryAddPatch(entry: entry),
      ]);
    }
    _emitEvent(SessionSummaryEvent(summary: _summaryOf(session)));
    _scheduleInitialPrompt(session, prompt);
    return _summaryOf(session);
  }

  Future<_SessionState> _spawnSession({
    required AgentDriver driver,
    required String agentId,
    required String? projectPath,
    required String? title,
    required String? parentId,
    required SessionOrigin origin,
  }) async {
    final id = 's${++_nextSessionNumber}';
    final now = _now();
    final resolvedProjectPath = projectPath ?? _scratchPath(id);
    SessionWorktree? worktree;
    if (projectPath != null) {
      worktree = await _worktrees.createForSession(
        projectPath: projectPath,
        sessionId: id,
      );
    }
    final session = _SessionState(
      id: id,
      agentId: agentId,
      projectPath: resolvedProjectPath,
      scratch: projectPath == null,
      worktree: worktree,
      title: title,
      status: SessionStatus.starting,
      attention: SessionAttention.none,
      permissionCount: 0,
      createdAt: now,
      updatedAt: now,
      parentId: parentId,
      origin: origin,
    );
    _sessions[id] = session;
    _emitEvent(SessionSummaryEvent(summary: _summaryOf(session)));

    try {
      final driverSession = await driver.start(
        cwd: worktree?.path ?? resolvedProjectPath,
        environment: _pluginEnvironment(),
      );
      session
        ..driverSession = driverSession
        ..agentSessionId = driverSession.agentSessionId
        ..status = SessionStatus.ready
        ..updatedAt = _now();
    } on Object catch (error) {
      session
        ..status = SessionStatus.failed
        ..error = formatPortErrorMessage(error)
        ..updatedAt = _now();
    }
    _emitEvent(SessionSummaryEvent(summary: _summaryOf(session)));
    return session;
  }

  void _scheduleInitialPrompt(
    _SessionState session,
    List<UserContent>? prompt,
  ) {
    if (prompt == null ||
        prompt.isEmpty ||
        session.status != SessionStatus.ready) {
      return;
    }
    final id = session.id;
    scheduleMicrotask(() {
      if (!_closed &&
          _sessions[id] == session &&
          session.turn == null &&
          session.driverSession != null) {
        _startTurn(session, prompt);
      }
    });
  }

  void _attachSubagent(_SessionState parent, String childId) {
    if (_closed) return;
    final entry = SubagentEntry(id: parent.nextEntryId(), sessionId: childId);
    parent.entries.add(entry);
    parent.updatedAt = _now();
    _emitPatchBatch(parent, [EntryAddPatch(entry: entry)]);
  }

  SessionSnapshot openSession(String sessionId) {
    final session = _requireSession(sessionId);
    return SessionSnapshot(
      session: _viewOf(session),
      entries: List<ThreadEntry>.unmodifiable(session.entries),
      seq: session.seq,
      epoch: _epoch,
      hostNow: _now(),
      older: null,
      plan: _latestPlan(session),
    );
  }

  SessionSnapshot snapshot(String sessionId, {int? from}) {
    final snapshot = openSession(sessionId);
    if (from == null) return snapshot;
    final entries = snapshot.entries
        .skip(from.clamp(0, snapshot.entries.length))
        .toList(growable: false);
    return SessionSnapshot(
      session: snapshot.session,
      entries: entries,
      seq: snapshot.seq,
      epoch: snapshot.epoch,
      hostNow: snapshot.hostNow,
      older: snapshot.older,
      plan: snapshot.plan,
    );
  }

  /// 打开会话；当前阶段事件广播给所有连接，不区分订阅者。
  void watch(String sessionId) {
    _requireSession(sessionId);
  }

  /// 取消关注；当前阶段为空操作。
  void unwatch(String sessionId) {
    _requireSession(sessionId);
  }

  /// 向会话发送一条消息，启动新回合。
  ///
  /// 回合进行中时作为插话排队：消息立即出现在线程里（标记 `steered`），
  /// 当前回合结束后自动作为下一回合发送。
  Future<void> prompt(String sessionId, List<UserContent> content) async {
    final session = _requireSession(sessionId);
    if (session.driverSession == null) {
      throw HostException(
        PortErrorCode.agentUnavailable,
        session.error ?? 'Agent is not ready',
      );
    }
    if (session.turn != null) {
      final now = _now();
      final entry = UserEntry(
        id: session.nextEntryId(),
        content: content,
        at: now,
        steered: true,
      );
      session.entries.add(entry);
      session.queuedPrompts.add(_QueuedPrompt(entry: entry, content: content));
      session.updatedAt = now;
      _emitPatchBatch(session, [
        EntryAddPatch(entry: entry),
        SessionUpdatePatch(changes: {'updatedAt': now}),
      ]);
      _emitEvent(SessionSummaryEvent(summary: _summaryOf(session)));
      return;
    }
    _startTurn(session, content);
  }

  /// 停止当前回合。
  void cancel(String sessionId) {
    final session = _requireSession(sessionId);
    final turn = session.turn;
    if (turn == null) return;
    final driverSession = session.driverSession;
    if (driverSession != null) unawaited(driverSession.cancel());
    _completeTurn(session, turn, StopReason.cancelled);
  }

  /// 回答一个待处理的权限请求。
  Future<void> respondPermission(PermissionsRespondParams params) async {
    final session = _requireSession(params.sessionId);
    final pending = session.pendingPermissions.remove(params.requestId);
    if (pending == null) {
      throw HostException(
        PortErrorCode.notFound,
        'No pending permission: ${params.requestId}',
      );
    }
    PermissionOption? option;
    final optionId = params.optionId;
    if (optionId != null) {
      for (final candidate in pending.options) {
        if (candidate.id == optionId) {
          option = candidate;
          break;
        }
      }
    }
    final answeredQuestions = _answeredQuestions(
      pending.questions,
      params.answers,
    );
    final PermissionResult result;
    if (option != null) {
      result = PermissionOptionResult(
        optionId: option.id,
        kind: option.kind,
        note: params.note,
        questions: answeredQuestions,
      );
    } else if (params.answers != null && params.answers!.isNotEmpty) {
      result = PermissionOptionResult(
        optionId: 'answers',
        kind: PermissionKind.allowOnce,
        questions: answeredQuestions,
      );
    } else {
      result = const PermissionCancelled();
    }
    _applyPermissionResult(session, pending.entryId, result);
    final now = _now();
    session
      ..permissionCount = session.pendingPermissions.length
      ..attention = session.pendingPermissions.isEmpty
          ? SessionAttention.none
          : SessionAttention.permission
      ..updatedAt = now;
    _emitEvent(SessionSummaryEvent(summary: _summaryOf(session)));

    final driverSession = session.driverSession;
    if (driverSession == null) return;
    try {
      await driverSession.respondPermission(
        params.requestId,
        PermissionAnswer(
          optionId: option?.id,
          note: params.note,
          answers: params.answers,
        ),
      );
    } on Object catch (error) {
      _addNotice(
        session,
        NoticeSeverity.error,
        '无法提交授权结果',
        formatPortErrorMessage(error),
      );
    }
  }

  /// 汇总全部会话的回合、工具调用、token 与费用。
  UsageSummary usageSummary() {
    var sessionCount = 0;
    var turnCount = 0;
    var toolCount = 0;
    var input = 0;
    var output = 0;
    var cacheRead = 0;
    var cacheWrite = 0;
    double? cost;
    final models = <String, _UsageAgg>{};
    for (final session in _sessions.values) {
      sessionCount += 1;
      for (final entry in session.entries) {
        if (entry is ToolEntry) toolCount += 1;
        if (entry is! TurnEndEntry) continue;
        turnCount += 1;
        final usage = entry.usage;
        if (usage == null) continue;
        if (usage.costUsd != null) cost = (cost ?? 0) + usage.costUsd!;
        for (final model in usage.models) {
          input += model.input;
          output += model.output;
          cacheRead += model.cacheRead;
          cacheWrite += model.cacheWrite;
          final agg = models.putIfAbsent(model.model, _UsageAgg.new);
          agg.input += model.input;
          agg.output += model.output;
          agg.cacheRead += model.cacheRead;
          agg.cacheWrite += model.cacheWrite;
          if (model.costUsd != null) {
            agg.cost = (agg.cost ?? 0) + model.costUsd!;
          }
        }
      }
    }
    final modelList = [
      for (final entry in models.entries)
        UsageModelSummary(
          model: entry.key,
          inputTokens: entry.value.input,
          outputTokens: entry.value.output,
          cacheReadTokens: entry.value.cacheRead,
          cacheWriteTokens: entry.value.cacheWrite,
          costUsd: entry.value.cost,
        ),
    ]..sort((a, b) => b.inputTokens.compareTo(a.inputTokens));
    return UsageSummary(
      sessionCount: sessionCount,
      turnCount: turnCount,
      toolCount: toolCount,
      inputTokens: input,
      outputTokens: output,
      cacheReadTokens: cacheRead,
      cacheWriteTokens: cacheWrite,
      costUsd: cost,
      models: modelList,
    );
  }

  /// 会话当前工作目录：有 worktree 时用 worktree，否则用项目目录（或临时目录）。
  String _workspaceRoot(_SessionState session) =>
      session.worktree?.path ?? session.projectPath;

  Future<T> _workspace<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on WorkspaceException catch (error) {
      throw HostException(PortErrorCode.invalidParams, error.message);
    }
  }

  /// 列出会话工作区某个目录下的文件与子目录。
  Future<List<WorkspaceFile>> listFiles(FilesListParams params) {
    final session = _requireSession(params.sessionId);
    return _workspace(
      () => listWorkspaceDirectory(_workspaceRoot(session), params.path),
    );
  }

  /// 读取工作区文本文件。
  Future<FileReadResult> readFile(FilesReadParams params) {
    final session = _requireSession(params.sessionId);
    return _workspace(
      () => readWorkspaceFile(_workspaceRoot(session), params.path),
    );
  }

  /// 保存工作区文本文件。
  Future<void> writeFile(FilesWriteParams params) {
    final session = _requireSession(params.sessionId);
    return _workspace(
      () =>
          writeWorkspaceFile(_workspaceRoot(session), params.path, params.text),
    );
  }

  /// 在工作区文本文件中搜索。
  Future<List<FileSearchMatch>> searchFiles(FilesSearchParams params) {
    final session = _requireSession(params.sessionId);
    return _workspace(
      () => searchWorkspaceFiles(
        _workspaceRoot(session),
        query: params.query,
        caseSensitive: params.caseSensitive,
      ),
    );
  }

  /// 工作区 Git 状态与最近提交。
  Future<GitStatusResult> gitStatus(GitStatusParams params) {
    final session = _requireSession(params.sessionId);
    return gitWorkspaceStatus(_workspaceRoot(session));
  }

  /// 工作区 unified diff。
  Future<GitDiffResult> gitDiff(GitDiffParams params) {
    final session = _requireSession(params.sessionId);
    return gitWorkspaceDiff(
      _workspaceRoot(session),
      path: params.path,
      staged: params.staged,
    );
  }

  /// 当前分支关联的 Pull Request；未安装 `gh` 或没有 PR 时为 null。
  Future<PullRequestInfo?> pullRequest(GitPullRequestParams params) {
    final session = _requireSession(params.sessionId);
    return gitWorkspacePullRequest(_workspaceRoot(session));
  }

  /// 在会话工作目录中执行一条 shell 命令。
  Future<TerminalRunResult> runTerminal(TerminalRunParams params) {
    final session = _requireSession(params.sessionId);
    return _workspace(
      () => runWorkspaceCommand(_workspaceRoot(session), params.command),
    );
  }

  /// 旁路问答：用当前 Agent 在独立的一次性会话里回答，不写入主线程。
  Future<SideQuestionResult> sideQuestion(SideQuestionParams params) async {
    final session = _requireSession(params.sessionId);
    final driver = _drivers[session.agentId];
    if (driver == null) {
      throw HostException(
        PortErrorCode.invalidParams,
        'Unknown agent: ${session.agentId}',
      );
    }
    final question = params.question.trim();
    if (question.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '问题不能为空');
    }
    AgentSession? temporary;
    try {
      temporary = await driver.start(
        cwd: _workspaceRoot(session),
        environment: _pluginEnvironment(),
      );
      final buffer = StringBuffer();
      final errors = <String>[];
      final events = temporary.runTurn(
        AgentTurnInput(
          text: _turnText(question),
          content: [TextUserContent(text: question)],
        ),
      );
      await for (final event in events.timeout(const Duration(seconds: 120))) {
        if (event is DriverTextDelta) {
          buffer.write(event.text);
        } else if (event is DriverError) {
          errors.add(event.message);
        } else if (event is DriverTurnEnded) {
          break;
        }
      }
      final answer = buffer.toString().trim();
      if (answer.isEmpty) {
        throw HostException(
          PortErrorCode.internal,
          errors.isEmpty ? 'Agent 没有返回回答' : errors.join('\n'),
        );
      }
      return SideQuestionResult(answer: answer);
    } on HostException {
      rethrow;
    } on Object catch (error) {
      throw HostException(
        PortErrorCode.internal,
        formatPortErrorMessage(error),
      );
    } finally {
      await temporary?.dispose();
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final session in _sessions.values) {
      final turn = session.turn;
      if (turn != null) {
        session.turn = null;
        await turn.subscription?.cancel();
      }
      await session.driverSession?.dispose();
    }
    await _events.close();
  }

  _SessionState _requireSession(String sessionId) {
    final session = _sessions[sessionId];
    if (session == null) {
      throw HostException(
        PortErrorCode.notFound,
        'No such session: $sessionId',
      );
    }
    return session;
  }

  String _scratchPath(String id) =>
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'athena-scratch-$id';

  void _startTurn(
    _SessionState session,
    List<UserContent> content, {
    UserEntry? existingEntry,
  }) {
    final driverSession = session.driverSession!;
    final now = _now();
    final title = session.title ?? _deriveTitle(content);
    session
      ..title = title
      ..status = SessionStatus.running
      ..attention = SessionAttention.none
      ..turnStartedAt = now
      ..turnStartUsed = null
      ..updatedAt = now;

    final patches = <Patch>[];
    if (existingEntry == null) {
      final userEntry = UserEntry(
        id: session.nextEntryId(),
        content: content,
        at: now,
      );
      session.entries.add(userEntry);
      patches.add(EntryAddPatch(entry: userEntry));
    }
    patches.add(
      SessionUpdatePatch(
        changes: {
          'status': session.status.wireName,
          'title': title,
          'attention': session.attention.wireName,
          'turnStartedAt': now,
          'turnStartUsed': null,
          'updatedAt': now,
        },
      ),
    );

    _emitPatchBatch(session, patches);
    _emitEvent(SessionSummaryEvent(summary: _summaryOf(session)));

    final turn = _TurnState();
    session.turn = turn;

    final Stream<DriverEvent> stream;
    try {
      stream = driverSession.runTurn(
        AgentTurnInput(text: _turnText(_promptText(content)), content: content),
      );
    } on Object catch (error) {
      _addNotice(
        session,
        NoticeSeverity.error,
        'Agent 无法开始回合',
        formatPortErrorMessage(error),
      );
      _completeTurn(session, turn, StopReason.cancelled);
      return;
    }

    turn.subscription = stream.listen(
      (event) => _handleDriverEvent(session, turn, event),
      onError: (Object error) {
        if (turn.finished) return;
        _addNotice(
          session,
          NoticeSeverity.error,
          'Agent 出错',
          formatPortErrorMessage(error),
        );
        _completeTurn(session, turn, StopReason.cancelled);
      },
      onDone: () {
        if (turn.finished) return;
        _addNotice(
          session,
          NoticeSeverity.error,
          'Agent 连接已结束',
          'Agent 在没有结束回合的情况下关闭了连接。',
        );
        _completeTurn(session, turn, StopReason.cancelled);
      },
    );
  }

  void _handleDriverEvent(
    _SessionState session,
    _TurnState turn,
    DriverEvent event,
  ) {
    if (turn.finished) return;
    switch (event) {
      case DriverThoughtDelta(:final text):
        _appendThought(session, turn, text);
      case DriverToolStarted(
        :final id,
        :final title,
        :final toolKind,
        :final rawInput,
      ):
        _finishThought(session, turn);
        _startTool(session, turn, id, title, toolKind, rawInput ?? '');
      case DriverToolUpdated(
        :final id,
        :final status,
        :final content,
        :final title,
      ):
        _updateTool(
          session,
          turn,
          id,
          status: status,
          content: content,
          title: title,
        );
      case DriverPlanUpdated(:final items):
        _updatePlan(session, turn, items);
      case DriverPermissionRequested():
        _requestPermission(session, turn, event);
      case DriverError(:final message):
        _addNotice(session, NoticeSeverity.error, 'Agent 出错', message);
      case DriverTextDelta(:final text):
        _finishThought(session, turn);
        _appendAgentText(session, turn, text);
      case DriverUsage(:final usage):
        turn.usage = usage;
      case DriverTurnEnded(:final stopReason):
        _completeTurn(session, turn, stopReason);
    }
  }

  void _appendThought(_SessionState session, _TurnState turn, String delta) {
    final id = turn.thoughtEntryId;
    if (id == null) {
      final entry = ThoughtEntry(
        id: session.nextEntryId(),
        markdown: delta,
        streaming: true,
      );
      turn.thoughtEntryId = entry.id;
      session.entries.add(entry);
      _emitPatchBatch(session, [EntryAddPatch(entry: entry)]);
      return;
    }
    final index = _entryIndex(session, id);
    final previous = session.entries[index] as ThoughtEntry;
    session.entries[index] = ThoughtEntry(
      id: previous.id,
      markdown: previous.markdown + delta,
      streaming: previous.streaming,
      durationMs: previous.durationMs,
    );
    _emitPatchBatch(session, [EntryAppendTextPatch(id: id, text: delta)]);
  }

  void _finishThought(_SessionState session, _TurnState turn) {
    final id = turn.thoughtEntryId;
    if (id == null) return;
    final index = _entryIndex(session, id);
    final previous = session.entries[index] as ThoughtEntry;
    if (!previous.streaming) return;
    final durationMs = turn.elapsedMs;
    session.entries[index] = ThoughtEntry(
      id: previous.id,
      markdown: previous.markdown,
      streaming: false,
      durationMs: durationMs,
    );
    _emitPatchBatch(session, [
      EntryUpdatePatch(
        id: id,
        changes: {'streaming': false, 'durationMs': durationMs},
      ),
    ]);
  }

  void _startTool(
    _SessionState session,
    _TurnState turn,
    String driverToolId,
    String title,
    ToolKind toolKind,
    String rawInput,
  ) {
    final existingId = turn.toolEntryIds[driverToolId];
    if (existingId != null) {
      final index = _entryIndex(session, existingId);
      final previous = session.entries[index];
      final changes = <String, Object?>{
        'title': title,
        'toolKind': toolKind.wireName,
        'status': ToolStatus.inProgress.wireName,
        'rawInput': rawInput.isEmpty ? null : rawInput,
      };
      session.entries[index] = ThreadEntry.fromJson({
        ...previous.toJson(),
        ...changes,
      });
      _emitPatchBatch(session, [
        EntryUpdatePatch(id: existingId, changes: changes),
      ]);
      return;
    }
    final id = session.nextEntryId();
    turn.toolEntryIds[driverToolId] = id;
    final pendingEntry = ToolEntry(
      id: id,
      title: title,
      toolKind: toolKind,
      status: ToolStatus.pending,
      content: const [],
      locations: const [],
      permission: null,
      permissionResult: null,
      rawInput: rawInput.isEmpty ? null : rawInput,
    );
    final runningEntry = ToolEntry(
      id: id,
      title: title,
      toolKind: toolKind,
      status: ToolStatus.inProgress,
      content: const [],
      locations: const [],
      permission: null,
      permissionResult: null,
      rawInput: rawInput.isEmpty ? null : rawInput,
    );
    session.entries.add(runningEntry);
    _emitPatchBatch(session, [
      EntryAddPatch(entry: pendingEntry),
      EntryUpdatePatch(
        id: id,
        changes: {'status': ToolStatus.inProgress.wireName},
      ),
    ]);
  }

  void _updateTool(
    _SessionState session,
    _TurnState turn,
    String driverToolId, {
    ToolStatus? status,
    List<ToolContent>? content,
    String? title,
  }) {
    final id = turn.toolEntryIds[driverToolId];
    if (id == null) return;
    final index = _entryIndex(session, id);
    final previous = session.entries[index] as ToolEntry;
    final changes = <String, Object?>{
      if (title != null && title.isNotEmpty) 'title': title,
      if (status != null) 'status': status.wireName,
      if (content != null)
        'content': content.map((item) => item.toJson()).toList(),
    };
    if (changes.isEmpty) return;
    final updated = ThreadEntry.fromJson({...previous.toJson(), ...changes});
    session.entries[index] = updated;
    _emitPatchBatch(session, [EntryUpdatePatch(id: id, changes: changes)]);
  }

  void _requestPermission(
    _SessionState session,
    _TurnState turn,
    DriverPermissionRequested event,
  ) {
    if (event.requestId.isEmpty) return;
    final pendingPermission = PendingPermission(
      requestId: event.requestId,
      options: event.options,
      questions: event.questions,
      reason: event.reason,
    );
    final existingId = event.toolId.isEmpty
        ? null
        : turn.toolEntryIds[event.toolId];
    final String entryId;
    if (existingId != null) {
      entryId = existingId;
      final index = _entryIndex(session, entryId);
      final previous = session.entries[index];
      final changes = <String, Object?>{
        'permission': pendingPermission.toJson(),
      };
      session.entries[index] = ThreadEntry.fromJson({
        ...previous.toJson(),
        ...changes,
      });
      _emitPatchBatch(session, [
        EntryUpdatePatch(id: entryId, changes: changes),
      ]);
    } else {
      entryId = session.nextEntryId();
      if (event.toolId.isNotEmpty) {
        turn.toolEntryIds[event.toolId] = entryId;
      }
      final entry = ToolEntry(
        id: entryId,
        title: event.title,
        toolKind: event.toolKind ?? ToolKind.other,
        status: ToolStatus.inProgress,
        content: const [],
        locations: const [],
        permission: pendingPermission,
        permissionResult: null,
        rawInput: event.rawInput,
      );
      session.entries.add(entry);
      _emitPatchBatch(session, [EntryAddPatch(entry: entry)]);
    }
    session.pendingPermissions[event.requestId] = _PendingPermission(
      turn: turn,
      entryId: entryId,
      options: event.options,
      questions: event.questions,
    );
    final now = _now();
    session
      ..permissionCount = session.pendingPermissions.length
      ..attention = SessionAttention.permission
      ..updatedAt = now;
    _emitEvent(SessionSummaryEvent(summary: _summaryOf(session)));
  }

  List<AnsweredQuestion>? _answeredQuestions(
    List<PendingQuestion>? questions,
    List<QuestionAnswer>? answers,
  ) {
    if (questions == null || questions.isEmpty) return null;
    final result = <AnsweredQuestion>[];
    for (var index = 0; index < questions.length; index++) {
      final question = questions[index];
      QuestionAnswer? answer;
      if (answers != null) {
        for (final candidate in answers) {
          if (candidate.question == index) {
            answer = candidate;
            break;
          }
        }
      }
      if (answer == null) {
        result.add(
          AnsweredQuestion(question: question.question, answered: false),
        );
        continue;
      }
      final labels = <String>[];
      for (final choice in answer.choices) {
        if (choice >= 0 && choice < question.options.length) {
          labels.add(question.options[choice].label);
        }
      }
      final text = answer.text?.trim();
      if (text != null && text.isNotEmpty) labels.add(text);
      if (question.secret) {
        result.add(
          AnsweredQuestion(question: question.question, answered: true),
        );
      } else {
        result.add(
          AnsweredQuestion(
            question: question.question,
            answered: labels.isNotEmpty,
            answer: labels.isEmpty ? null : labels.join(', '),
          ),
        );
      }
    }
    return result;
  }

  void _applyPermissionResult(
    _SessionState session,
    String entryId,
    PermissionResult result,
  ) {
    final index = _entryIndex(session, entryId);
    final previous = session.entries[index];
    final changes = <String, Object?>{
      'permission': null,
      'permissionResult': result.toJson(),
    };
    session.entries[index] = ThreadEntry.fromJson({
      ...previous.toJson(),
      ...changes,
    });
    _emitPatchBatch(session, [EntryUpdatePatch(id: entryId, changes: changes)]);
  }

  void _updatePlan(
    _SessionState session,
    _TurnState turn,
    List<PlanItem> items,
  ) {
    final existingId = turn.planEntryId;
    if (existingId == null) {
      final entry = PlanEntry(id: session.nextEntryId(), items: items);
      turn.planEntryId = entry.id;
      session.entries.add(entry);
      _emitPatchBatch(session, [EntryAddPatch(entry: entry)]);
      return;
    }
    final index = _entryIndex(session, existingId);
    final previous = session.entries[index] as PlanEntry;
    session.entries[index] = PlanEntry(
      id: previous.id,
      items: items,
      updatedAt: _now(),
    );
    _emitPatchBatch(session, [
      EntryUpdatePatch(
        id: existingId,
        changes: {'items': items.map((item) => item.toJson()).toList()},
      ),
    ]);
  }

  void _addNotice(
    _SessionState session,
    NoticeSeverity severity,
    String title,
    String description,
  ) {
    final entry = NoticeEntry(
      id: session.nextEntryId(),
      severity: severity,
      title: title,
      description: description,
    );
    session.entries.add(entry);
    _emitPatchBatch(session, [EntryAddPatch(entry: entry)]);
  }

  void _appendAgentText(_SessionState session, _TurnState turn, String delta) {
    final id = turn.agentEntryId;
    if (id == null) {
      final entry = AgentEntry(
        id: session.nextEntryId(),
        markdown: delta,
        attachments: const [],
        streaming: true,
      );
      turn.agentEntryId = entry.id;
      session.entries.add(entry);
      _emitPatchBatch(session, [EntryAddPatch(entry: entry)]);
      return;
    }
    final index = _entryIndex(session, id);
    final previous = session.entries[index] as AgentEntry;
    session.entries[index] = AgentEntry(
      id: previous.id,
      markdown: previous.markdown + delta,
      attachments: previous.attachments,
      streaming: previous.streaming,
      at: previous.at,
      proactive: previous.proactive,
    );
    _emitPatchBatch(session, [EntryAppendTextPatch(id: id, text: delta)]);
  }

  void _finishAgent(_SessionState session, _TurnState turn) {
    final id = turn.agentEntryId;
    if (id == null) return;
    final index = _entryIndex(session, id);
    final previous = session.entries[index] as AgentEntry;
    if (!previous.streaming) return;
    session.entries[index] = AgentEntry(
      id: previous.id,
      markdown: previous.markdown,
      attachments: previous.attachments,
      streaming: false,
      at: previous.at,
      proactive: previous.proactive,
    );
    _emitPatchBatch(session, [
      EntryUpdatePatch(id: id, changes: {'streaming': false}),
    ]);
  }

  void _completeTurn(
    _SessionState session,
    _TurnState turn,
    StopReason reason,
  ) {
    if (turn.finished) return;
    turn.finished = true;

    _finishThought(session, turn);
    _finishAgent(session, turn);

    final extraPatches = <Patch>[];
    final finishedPermissions = <String>[];
    for (final pending in session.pendingPermissions.entries.toList(
      growable: false,
    )) {
      if (!identical(pending.value.turn, turn)) continue;
      finishedPermissions.add(pending.key);
      final changes = <String, Object?>{
        'permission': null,
        'permissionResult': const PermissionCancelled().toJson(),
      };
      final index = _entryIndex(session, pending.value.entryId);
      session.entries[index] = ThreadEntry.fromJson({
        ...session.entries[index].toJson(),
        ...changes,
      });
      extraPatches.add(
        EntryUpdatePatch(id: pending.value.entryId, changes: changes),
      );
    }
    for (final requestId in finishedPermissions) {
      session.pendingPermissions.remove(requestId);
    }

    final now = _now();
    final endEntry = TurnEndEntry(
      id: session.nextEntryId(),
      stopReason: reason,
      durationMs: turn.elapsedMs,
      usage: turn.usage,
    );
    session.entries.add(endEntry);
    session
      ..status = SessionStatus.ready
      ..permissionCount = session.pendingPermissions.length
      ..attention = SessionAttention.none
      ..turnStartedAt = null
      ..turnStartUsed = null
      ..updatedAt = now
      ..turn = null;

    _emitPatchBatch(session, [
      EntryAddPatch(entry: endEntry),
      ...extraPatches,
      SessionUpdatePatch(
        changes: {
          'status': session.status.wireName,
          'turnStartedAt': null,
          'turnStartUsed': null,
          'updatedAt': now,
        },
      ),
    ]);
    _emitEvent(SessionSummaryEvent(summary: _summaryOf(session)));
    unawaited(turn.subscription?.cancel());

    // 当前回合结束后接上排队的插话消息。
    if (session.queuedPrompts.isNotEmpty &&
        !_closed &&
        _sessions[session.id] == session &&
        session.driverSession != null) {
      final queued = session.queuedPrompts.removeAt(0);
      scheduleMicrotask(() {
        if (_closed ||
            _sessions[session.id] != session ||
            session.turn != null ||
            session.driverSession == null) {
          return;
        }
        _startTurn(session, queued.content, existingEntry: queued.entry);
      });
    }
  }

  int _entryIndex(_SessionState session, String entryId) {
    final index = session.entries.indexWhere((entry) => entry.id == entryId);
    if (index < 0) {
      throw HostException(
        PortErrorCode.internal,
        'Patch targets unknown entry: $entryId',
      );
    }
    return index;
  }

  void _emitPatchBatch(_SessionState session, List<Patch> patches) {
    if (_closed) return;
    session.seq += 1;
    _emitEvent(
      SessionPatchesEvent(
        batch: PatchBatch(
          sessionId: session.id,
          seq: session.seq,
          epoch: _epoch,
          patches: patches,
        ),
      ),
    );
  }

  void _emitEvent(HostEvent event) {
    if (_closed) return;
    _events.add(event);
  }

  SessionSummary _summaryOf(_SessionState session) => SessionSummary(
    id: session.id,
    agentId: session.agentId,
    projectPath: session.projectPath,
    scratch: session.scratch,
    title: session.title,
    status: session.status,
    error: session.error,
    attention: session.attention,
    permissionCount: session.permissionCount,
    createdAt: session.createdAt,
    updatedAt: session.updatedAt,
    parentId: session.parentId,
    origin: session.origin,
    description: null,
    missing: false,
    branch: null,
    pinnedAt: null,
    archivedAt: session.archivedAt,
    acpSessionId:
        session.driverSession?.agentSessionId ?? session.agentSessionId,
    model: null,
    worktree: session.worktree,
  );

  SessionView _viewOf(_SessionState session) => SessionView(
    id: session.id,
    agentId: session.agentId,
    projectPath: session.projectPath,
    acpSessionId:
        session.driverSession?.agentSessionId ?? session.agentSessionId,
    status: session.status,
    title: session.title,
    error: session.error == null ? null : SessionError(message: session.error!),
    turnStartedAt: session.turnStartedAt,
    turnStartUsed: session.turnStartUsed,
    createdAt: session.createdAt,
    updatedAt: session.updatedAt,
    parentId: session.parentId,
    origin: session.origin,
    queuePaused: false,
  );

  PlanEntry? _latestPlan(_SessionState session) {
    for (final entry in session.entries.reversed) {
      if (entry is PlanEntry) return entry;
    }
    return null;
  }

  Map<String, String>? _pluginEnvironment() {
    final environment = _environmentProvider?.call();
    if (environment == null || environment.isEmpty) return null;
    return environment;
  }

  String _turnText(String raw) {
    final instructions = _instructionsProvider?.call() ?? const <String>[];
    if (instructions.isEmpty) return raw;
    return '${instructions.join('\n\n')}\n\n$raw';
  }

  String _promptText(List<UserContent> content) =>
      content.whereType<TextUserContent>().map((item) => item.text).join('\n');

  String _deriveTitle(List<UserContent> content) {
    final text = _promptText(content).trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return 'New session';
    const maxLength = 40;
    return text.length <= maxLength ? text : '${text.substring(0, maxLength)}…';
  }
}

class _SessionState {
  _SessionState({
    required this.id,
    required this.agentId,
    required this.projectPath,
    required this.scratch,
    this.worktree,
    required this.title,
    required this.status,
    required this.attention,
    required this.permissionCount,
    required this.createdAt,
    required this.updatedAt,
    required this.parentId,
    required this.origin,
  });

  final String id;
  final String agentId;
  final String projectPath;
  final bool scratch;
  final SessionWorktree? worktree;
  String? title;
  SessionStatus status;
  SessionAttention attention;
  int permissionCount;
  final int createdAt;
  int updatedAt;
  final String? parentId;
  final SessionOrigin origin;
  String? error;
  String? agentSessionId;
  int? archivedAt;
  int? turnStartedAt;
  double? turnStartUsed;

  AgentSession? driverSession;

  final Map<String, _PendingPermission> pendingPermissions = {};
  final List<_QueuedPrompt> queuedPrompts = [];

  final List<ThreadEntry> entries = [];
  int seq = 0;
  int _entryNumber = 0;
  _TurnState? turn;

  String nextEntryId() => 'e${++_entryNumber}';
}

class _TurnState {
  final Stopwatch _stopwatch = Stopwatch()..start();
  StreamSubscription<DriverEvent>? subscription;
  bool finished = false;
  String? thoughtEntryId;
  String? agentEntryId;
  String? planEntryId;
  final Map<String, String> toolEntryIds = {};
  TurnUsage? usage;

  int get elapsedMs => _stopwatch.elapsedMilliseconds;
}

class _PendingPermission {
  _PendingPermission({
    required this.turn,
    required this.entryId,
    required this.options,
    this.questions,
  });

  final _TurnState turn;
  final String entryId;
  final List<PermissionOption> options;
  final List<PendingQuestion>? questions;
}

/// 回合进行中收到、等待当前回合结束后发送的插话消息。
class _QueuedPrompt {
  const _QueuedPrompt({required this.entry, required this.content});

  /// 发送时已加入线程的用户消息条目。
  final UserEntry entry;
  final List<UserContent> content;
}

class _UsageAgg {
  int input = 0;
  int output = 0;
  int cacheRead = 0;
  int cacheWrite = 0;
  double? cost;
}
