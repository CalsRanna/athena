import 'dart:async';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/src/daemon_client.dart';
import 'package:athena_desktop/src/daemon_locator.dart';
import 'package:athena_desktop/src/patch_apply.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';

/// 找到本地 daemon 端点的方式（测试可替换）。
typedef DaemonEndpointLocator = Future<DaemonEndpoint> Function();

/// 选择项目文件夹的方式（测试可替换）。
typedef ProjectPicker = Future<String?> Function();

Future<String?> _defaultProjectPicker() => getDirectoryPath();

enum WorkbenchConnectionState { connecting, connected, error }

/// 工作台状态：连接 daemon、会话列表、当前会话快照与事件处理。
class WorkbenchController extends ChangeNotifier {
  WorkbenchController({
    DaemonConnection? connection,
    DaemonEndpointLocator? locateDaemon,
    ProjectPicker? pickProject,
  }) : _connection = connection ?? DaemonClient(),
       _locateDaemon = locateDaemon ?? DaemonLocator.ensureRunning,
       _pickProject = pickProject ?? _defaultProjectPicker;

  final DaemonConnection _connection;
  final DaemonEndpointLocator _locateDaemon;
  final ProjectPicker _pickProject;
  StreamSubscription<HostEvent>? _eventSubscription;
  StreamSubscription<void>? _closedSubscription;

  WorkbenchConnectionState connectionState =
      WorkbenchConnectionState.connecting;
  String? connectionError;
  String? actionError;
  List<AgentInfo> agents = const [];
  String selectedAgentId = '';
  String? selectedProjectPath;
  List<SessionSummary> sessions = const [];
  String? selectedSessionId;
  SessionSnapshot? snapshot;
  bool _disposed = false;
  bool _resyncing = false;

  bool get isConnected => connectionState == WorkbenchConnectionState.connected;

  bool get isTurnRunning => snapshot?.session.status == SessionStatus.running;

  String get _sessionAgentId =>
      selectedAgentId.isEmpty ? 'fake' : selectedAgentId;

  Future<void> start() async {
    await _eventSubscription?.cancel();
    await _closedSubscription?.cancel();
    connectionState = WorkbenchConnectionState.connecting;
    connectionError = null;
    notifyListeners();

    try {
      final endpoint = await _locateDaemon();
      await _connection.connect(endpoint);
    } on Object catch (error) {
      connectionState = WorkbenchConnectionState.error;
      connectionError = formatPortErrorMessage(error);
      notifyListeners();
      return;
    }

    _eventSubscription = _connection.events.listen(_onEvent);
    _closedSubscription = _connection.onClosed.listen(
      (_) => _onConnectionClosed(),
    );
    connectionState = WorkbenchConnectionState.connected;
    notifyListeners();

    await _refreshAgents();
    await _refreshSessions();
    final selected = selectedSessionId;
    if (selected != null && sessions.any((item) => item.id == selected)) {
      await selectSession(selected);
    } else if (sessions.isNotEmpty) {
      await selectSession(sessions.last.id);
    } else {
      if (selected != null) {
        selectedSessionId = null;
        snapshot = null;
        notifyListeners();
      }
    }
  }

  Future<void> retry() => start();

  Future<void> _refreshAgents() async {
    try {
      final result = await _connection.request(
        HostMethods.agentsList,
        const <String, Object?>{},
      );
      agents = decodeAgentInfos(result);
      final availableIds = [
        for (final agent in agents)
          if (agent.available) agent.id,
      ];
      if (selectedAgentId.isEmpty || !availableIds.contains(selectedAgentId)) {
        if (availableIds.contains('claude-code')) {
          selectedAgentId = 'claude-code';
        } else if (availableIds.contains('fake') || availableIds.isEmpty) {
          selectedAgentId = 'fake';
        } else {
          selectedAgentId = availableIds.first;
        }
      }
      notifyListeners();
    } on Object {
      // 旧版 daemon 可能没有 agents.list：保留内置 fake。
    }
  }

  /// 选择新会话使用的工作目录（用户取消则保持原值）。
  Future<void> chooseProject() async {
    try {
      final path = await _pickProject();
      if (path == null || path.trim().isEmpty) return;
      selectedProjectPath = path;
      notifyListeners();
    } on Object catch (error) {
      actionError = formatPortErrorMessage(error);
      notifyListeners();
    }
  }

  /// 清除已选项目，之后的新会话使用临时目录。
  void clearProject() {
    if (selectedProjectPath == null) return;
    selectedProjectPath = null;
    notifyListeners();
  }

  /// 选择新会话使用的 Agent。
  void selectAgent(String agentId) {
    if (agentId == selectedAgentId) return;
    selectedAgentId = agentId;
    notifyListeners();
  }

  Future<void> _refreshSessions() async {
    try {
      final result = await _connection.request(
        HostMethods.sessionsList,
        const SessionsListParams().toJson(),
      );
      sessions = decodeSessionSummaries(result);
      notifyListeners();
    } on Object catch (error) {
      actionError = formatPortErrorMessage(error);
      notifyListeners();
    }
  }

  Future<void> createSession() async {
    if (!isConnected) return;
    actionError = null;
    try {
      final result = await _connection.request(
        HostMethods.sessionsCreate,
        SessionsCreateParams(
          agentId: _sessionAgentId,
          projectPath: selectedProjectPath,
        ).toJson(),
      );
      final summary = SessionSummary.fromJson(
        jsonValueMap(result, r'$.create'),
      );
      _upsertSummary(summary);
      await selectSession(summary.id);
    } on Object catch (error) {
      actionError = formatPortErrorMessage(error);
      notifyListeners();
    }
  }

  Future<void> selectSession(String sessionId) async {
    if (!isConnected) return;
    final previous = selectedSessionId;
    if (previous != null && previous != sessionId) {
      _ignore(
        _connection.request(
          HostMethods.sessionsUnwatch,
          SessionIdParams(sessionId: previous).toJson(),
        ),
      );
    }
    selectedSessionId = sessionId;
    actionError = null;
    notifyListeners();
    try {
      final result = await _connection.request(
        HostMethods.sessionsOpen,
        SessionIdParams(sessionId: sessionId).toJson(),
      );
      if (selectedSessionId != sessionId) return;
      snapshot = SessionSnapshot.fromJson(jsonValueMap(result, r'$.open'));
      _ignore(
        _connection.request(
          HostMethods.sessionsWatch,
          SessionIdParams(sessionId: sessionId).toJson(),
        ),
      );
      notifyListeners();
    } on Object catch (error) {
      actionError = formatPortErrorMessage(error);
      notifyListeners();
    }
  }

  /// 发送一条消息：没有当前会话时创建新会话并附带首条消息。
  Future<void> sendPrompt(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !isConnected) return;
    actionError = null;
    try {
      final current = snapshot;
      if (current == null) {
        final result = await _connection.request(
          HostMethods.sessionsCreate,
          SessionsCreateParams(
            agentId: _sessionAgentId,
            projectPath: selectedProjectPath,
            prompt: [TextUserContent(text: trimmed)],
          ).toJson(),
        );
        final summary = SessionSummary.fromJson(
          jsonValueMap(result, r'$.create'),
        );
        _upsertSummary(summary);
        await selectSession(summary.id);
      } else {
        await _connection.request(
          HostMethods.sessionsPrompt,
          SessionsPromptParams(
            sessionId: current.session.id,
            content: [TextUserContent(text: trimmed)],
          ).toJson(),
        );
      }
    } on Object catch (error) {
      actionError = formatPortErrorMessage(error);
      notifyListeners();
    }
  }

  /// 回答当前会话中一个待处理的权限请求。
  Future<void> respondPermission(String requestId, String optionId) async {
    await _respondPermission(
      requestId,
      PermissionsRespondParams(
        sessionId: snapshot?.session.id ?? '',
        requestId: requestId,
        optionId: optionId,
      ),
    );
  }

  /// 提交结构化提问的回答。
  Future<void> respondWithAnswers(
    String requestId,
    List<QuestionAnswer> answers,
  ) async {
    await _respondPermission(
      requestId,
      PermissionsRespondParams(
        sessionId: snapshot?.session.id ?? '',
        requestId: requestId,
        answers: answers,
      ),
    );
  }

  Future<void> _respondPermission(
    String requestId,
    PermissionsRespondParams params,
  ) async {
    final current = snapshot;
    if (current == null || params.sessionId.isEmpty) return;
    actionError = null;
    try {
      await _connection.request(
        HostMethods.permissionsRespond,
        params.toJson(),
      );
    } on Object catch (error) {
      actionError = formatPortErrorMessage(error);
      notifyListeners();
    }
  }

  Future<void> cancelTurn() async {
    final current = snapshot;
    if (current == null) return;
    try {
      await _connection.request(
        HostMethods.sessionsCancel,
        SessionIdParams(sessionId: current.session.id).toJson(),
      );
    } on Object catch (error) {
      actionError = formatPortErrorMessage(error);
      notifyListeners();
    }
  }

  void _onEvent(HostEvent event) {
    switch (event) {
      case SessionSummaryEvent(:final summary):
        _upsertSummary(summary);
        notifyListeners();
      case SessionPatchesEvent(:final batch):
        final current = snapshot;
        if (current == null || current.session.id != batch.sessionId) break;
        if (batch.seq <= current.seq) break;
        if (batch.seq != current.seq + 1) {
          unawaited(_resync(batch.sessionId));
          break;
        }
        snapshot = applyPatchBatch(current, batch);
        notifyListeners();
      case SessionRemovedEvent(:final sessionId):
        sessions = [
          for (final summary in sessions)
            if (summary.id != sessionId) summary,
        ];
        if (selectedSessionId == sessionId) {
          selectedSessionId = null;
          snapshot = null;
        }
        notifyListeners();
      default:
        break;
    }
  }

  Future<void> _resync(String sessionId) async {
    if (_resyncing) return;
    _resyncing = true;
    try {
      await selectSession(sessionId);
    } finally {
      _resyncing = false;
    }
  }

  void _onConnectionClosed() {
    if (_disposed) return;
    connectionState = WorkbenchConnectionState.error;
    connectionError = '与 daemon 的连接已断开';
    notifyListeners();
  }

  void _upsertSummary(SessionSummary summary) {
    final index = sessions.indexWhere((item) => item.id == summary.id);
    if (index < 0) {
      sessions = [...sessions, summary];
    } else {
      final next = List<SessionSummary>.of(sessions);
      next[index] = summary;
      sessions = next;
    }
  }

  void _ignore(Future<Object?> future) {
    unawaited(future.catchError((Object _) => null));
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_eventSubscription?.cancel());
    unawaited(_closedSubscription?.cancel());
    unawaited(_connection.close());
    super.dispose();
  }
}
