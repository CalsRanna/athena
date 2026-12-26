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

/// 应用内通知：后台会话等待授权或完成时提示用户。
class WorkbenchNoticeItem {
  const WorkbenchNoticeItem({required this.sessionId, required this.message});

  final String sessionId;
  final String message;
}

/// 工作台中的一个窗格：展示一个会话，或等待新会话。
class WorkbenchPane {
  WorkbenchPane({required this.key});

  final String key;
  String? sessionId;
  SessionSnapshot? snapshot;
}

/// 工作台状态：连接 daemon、会话列表、多个会话窗格与事件处理。
class WorkbenchController extends ChangeNotifier {
  WorkbenchController({
    DaemonConnection? connection,
    DaemonEndpointLocator? locateDaemon,
    ProjectPicker? pickProject,
  }) : _connection = connection ?? DaemonClient(),
       _locateDaemon = locateDaemon ?? DaemonLocator.ensureRunning,
       _pickProject = pickProject ?? _defaultProjectPicker;

  /// 最多同时打开的分屏数（对齐 Kettu 的九格）。
  static const int maxPanes = 9;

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

  /// 最新一条应用内通知；没有时为 null。
  WorkbenchNoticeItem? notice;

  /// 工作流运行列表（来自 `workflows.runs.list` 与广播事件），最新在前。
  List<WorkflowRun> workflowRuns = const [];

  /// 分屏窗格；始终至少有一个。
  final List<WorkbenchPane> panes = [WorkbenchPane(key: 'p1')];
  int _nextPaneNumber = 1;
  String activePaneKey = 'p1';
  bool _disposed = false;
  bool _resyncing = false;

  bool get isConnected => connectionState == WorkbenchConnectionState.connected;

  WorkbenchPane get activePane {
    for (final pane in panes) {
      if (pane.key == activePaneKey) return pane;
    }
    return panes.first;
  }

  WorkbenchPane? paneByKey(String? key) {
    if (key == null) return null;
    for (final pane in panes) {
      if (pane.key == key) return pane;
    }
    return null;
  }

  /// 当前活动窗格的会话快照。
  SessionSnapshot? get snapshot => activePane.snapshot;

  /// 当前活动窗格的会话 id。
  String? get selectedSessionId => activePane.sessionId;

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

    final ids = {for (final summary in sessions) summary.id};
    for (final pane in panes) {
      final sessionId = pane.sessionId;
      if (sessionId != null && !ids.contains(sessionId)) {
        pane.sessionId = null;
        pane.snapshot = null;
      }
    }
    final active = activePane;
    if (active.sessionId != null) {
      await _openIntoPane(active, active.sessionId!);
    } else if (panes.length == 1 && sessions.isNotEmpty) {
      await selectSession(sessions.last.id);
    } else {
      notifyListeners();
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

  /// 激活某个窗格。
  void activatePane(String key) {
    if (activePaneKey == key) return;
    if (paneByKey(key) == null) return;
    activePaneKey = key;
    notifyListeners();
  }

  /// 新增一个空窗格并激活它（最多 [maxPanes] 个）。
  Future<void> addPane({String? sessionId}) async {
    if (panes.length >= maxPanes) return;
    final pane = WorkbenchPane(key: 'p${++_nextPaneNumber}');
    panes.add(pane);
    activePaneKey = pane.key;
    notifyListeners();
    if (sessionId != null) await selectSession(sessionId, paneKey: pane.key);
  }

  String _requireSessionId({String? paneKey}) {
    final id = (paneByKey(paneKey) ?? activePane).sessionId;
    if (id == null) throw StateError('当前窗格还没有会话');
    return id;
  }

  Future<Object?> _workspaceRequest(String method, JsonMap params) async {
    if (!isConnected) throw StateError('未连接 daemon');
    return _connection.request(method, params);
  }

  /// 列出会话工作区某个目录下的文件与子目录。
  Future<List<WorkspaceFile>> listFiles(String path, {String? paneKey}) async {
    final result = await _workspaceRequest(
      HostMethods.filesList,
      FilesListParams(
        sessionId: _requireSessionId(paneKey: paneKey),
        path: path,
      ).toJson(),
    );
    return [
      for (final item in jsonValueList(result, r'$'))
        WorkspaceFile.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  /// 读取工作区文本文件。
  Future<FileReadResult> readFile(String path, {String? paneKey}) async {
    final result = await _workspaceRequest(
      HostMethods.filesRead,
      FilesReadParams(
        sessionId: _requireSessionId(paneKey: paneKey),
        path: path,
      ).toJson(),
    );
    return FileReadResult.fromJson(jsonValueMap(result, r'$.read'));
  }

  /// 保存工作区文本文件。
  Future<void> writeFile(String path, String text, {String? paneKey}) async {
    await _workspaceRequest(
      HostMethods.filesWrite,
      FilesWriteParams(
        sessionId: _requireSessionId(paneKey: paneKey),
        path: path,
        text: text,
      ).toJson(),
    );
  }

  /// 在工作区文本文件中搜索。
  Future<List<FileSearchMatch>> searchFiles(
    String query, {
    String? paneKey,
  }) async {
    final result = await _workspaceRequest(
      HostMethods.filesSearch,
      FilesSearchParams(
        sessionId: _requireSessionId(paneKey: paneKey),
        query: query,
      ).toJson(),
    );
    return [
      for (final item in jsonValueList(result, r'$'))
        FileSearchMatch.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  /// 工作区 Git 状态与最近提交。
  Future<GitStatusResult> gitStatus({String? paneKey}) async {
    final result = await _workspaceRequest(
      HostMethods.gitStatus,
      GitStatusParams(sessionId: _requireSessionId(paneKey: paneKey)).toJson(),
    );
    return GitStatusResult.fromJson(jsonValueMap(result, r'$.gitStatus'));
  }

  /// 工作区 unified diff。
  Future<GitDiffResult> gitDiff({
    String? path,
    bool staged = false,
    String? paneKey,
  }) async {
    final result = await _workspaceRequest(
      HostMethods.gitDiff,
      GitDiffParams(
        sessionId: _requireSessionId(paneKey: paneKey),
        path: path,
        staged: staged,
      ).toJson(),
    );
    return GitDiffResult.fromJson(jsonValueMap(result, r'$.gitDiff'));
  }

  /// 当前分支关联的 Pull Request；没有或不可用时为 null。
  Future<PullRequestInfo?> gitPullRequest({String? paneKey}) async {
    final result = await _workspaceRequest(
      HostMethods.gitPr,
      GitPullRequestParams(sessionId: _requireSessionId(paneKey: paneKey))
          .toJson(),
    );
    if (result == null) return null;
    return PullRequestInfo.fromJson(jsonValueMap(result, r'$.gitPr'));
  }

  /// 在会话工作目录中执行一条 shell 命令。
  Future<TerminalRunResult> runTerminal(
    String command, {
    String? paneKey,
  }) async {
    final result = await _workspaceRequest(
      HostMethods.terminalRun,
      TerminalRunParams(
        sessionId: _requireSessionId(paneKey: paneKey),
        command: command,
      ).toJson(),
    );
    return TerminalRunResult.fromJson(jsonValueMap(result, r'$.terminalRun'));
  }

  /// 旁路问答：不写入会话线程的一次性回答。
  Future<SideQuestionResult> sideQuestion(
    String question, {
    String? paneKey,
  }) async {
    final result = await _workspaceRequest(
      HostMethods.sessionsSideQuestion,
      SideQuestionParams(
        sessionId: _requireSessionId(paneKey: paneKey),
        question: question,
      ).toJson(),
    );
    return SideQuestionResult.fromJson(jsonValueMap(result, r'$.sideQuestion'));
  }

  /// 列出所有定时任务。
  Future<List<Routine>> listRoutines() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.routinesList,
      const {},
    );
    return [
      for (final item in jsonValueList(result, r'$'))
        Routine.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  /// 创建定时任务。
  Future<Routine> createRoutine(RoutineCreateParams params) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.routinesCreate,
      params.toJson(),
    );
    return Routine.fromJson(jsonValueMap(result, r'$.routinesCreate'));
  }

  /// 修改定时任务。
  Future<Routine> updateRoutine(RoutineUpdateParams params) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.routinesUpdate,
      params.toJson(),
    );
    return Routine.fromJson(jsonValueMap(result, r'$.routinesUpdate'));
  }

  /// 删除定时任务。
  Future<void> deleteRoutine(String id) async {
    if (!isConnected) throw StateError('未连接 daemon');
    await _connection.request(
      HostMethods.routinesDelete,
      RoutineIdParams(id: id).toJson(),
    );
  }

  /// 立即运行一次定时任务，返回它创建的会话摘要。
  Future<SessionSummary> runRoutine(String id) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.routinesRun,
      RoutineIdParams(id: id).toJson(),
    );
    final summary = SessionSummary.fromJson(
      jsonValueMap(result, r'$.routinesRun'),
    );
    _upsertSummary(summary);
    notifyListeners();
    return summary;
  }

  /// 列出工作流定义。
  Future<List<WorkflowDefinition>> listWorkflows() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.workflowsList,
      const {},
    );
    return [
      for (final item in jsonValueList(result, r'$'))
        WorkflowDefinition.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  /// 创建工作流。
  Future<WorkflowDefinition> createWorkflow(WorkflowCreateParams params) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.workflowsCreate,
      params.toJson(),
    );
    return WorkflowDefinition.fromJson(
      jsonValueMap(result, r'$.workflowsCreate'),
    );
  }

  /// 删除工作流。
  Future<void> deleteWorkflow(String id) async {
    if (!isConnected) throw StateError('未连接 daemon');
    await _connection.request(
      HostMethods.workflowsDelete,
      WorkflowIdParams(id: id).toJson(),
    );
  }

  /// 读取工作流运行列表并同步到 [workflowRuns]。
  Future<List<WorkflowRun>> listWorkflowRuns() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.workflowsRunsList,
      const {},
    );
    workflowRuns = [
      for (final item in jsonValueList(result, r'$'))
        WorkflowRun.fromJson(jsonValueMap(item, r'$[]')),
    ];
    notifyListeners();
    return workflowRuns;
  }

  /// 启动一个工作流运行。
  Future<WorkflowRun> runWorkflow(String workflowId) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.workflowsRun,
      WorkflowRunParams(workflowId: workflowId).toJson(),
    );
    final run = WorkflowRun.fromJson(jsonValueMap(result, r'$.workflowsRun'));
    _upsertWorkflowRun(run);
    notifyListeners();
    return run;
  }

  /// 审核一个等待中的工作流步骤。
  Future<WorkflowRun> approveWorkflow(
    String runId, {
    required bool approved,
  }) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.workflowsApprove,
      WorkflowApproveParams(runId: runId, approved: approved).toJson(),
    );
    final run = WorkflowRun.fromJson(
      jsonValueMap(result, r'$.workflowsApprove'),
    );
    _upsertWorkflowRun(run);
    notifyListeners();
    return run;
  }

  void _upsertWorkflowRun(WorkflowRun run) {
    final index = workflowRuns.indexWhere((item) => item.id == run.id);
    if (index >= 0) {
      workflowRuns = [...workflowRuns]..[index] = run;
    } else {
      workflowRuns = [run, ...workflowRuns];
    }
  }

  /// 读取全部会话的用量与费用汇总。
  Future<UsageSummary> usageSummary() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.usageSummary,
      const {},
    );
    return UsageSummary.fromJson(jsonValueMap(result, r'$.usageSummary'));
  }

  /// 列出所有 Artifacts。
  Future<List<Artifact>> listArtifacts() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.artifactsList,
      const {},
    );
    return [
      for (final item in jsonValueList(result, r'$'))
        Artifact.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  /// 创建 Artifact（初始版本 1）。
  Future<Artifact> createArtifact(ArtifactCreateParams params) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.artifactsCreate,
      params.toJson(),
    );
    return Artifact.fromJson(jsonValueMap(result, r'$.artifactsCreate'));
  }

  /// 保存新版本。
  Future<Artifact> updateArtifact(ArtifactUpdateParams params) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.artifactsUpdate,
      params.toJson(),
    );
    return Artifact.fromJson(jsonValueMap(result, r'$.artifactsUpdate'));
  }

  /// 把旧版本内容还原为新版本。
  Future<Artifact> revertArtifact(ArtifactRevertParams params) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.artifactsRevert,
      params.toJson(),
    );
    return Artifact.fromJson(jsonValueMap(result, r'$.artifactsRevert'));
  }

  /// 删除 Artifact。
  Future<void> deleteArtifact(String id) async {
    if (!isConnected) throw StateError('未连接 daemon');
    await _connection.request(
      HostMethods.artifactsDelete,
      ArtifactIdParams(id: id).toJson(),
    );
  }

  /// 列出制品评论。
  Future<List<ArtifactComment>> listArtifactComments(String artifactId) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.artifactsCommentsList,
      ArtifactCommentsListParams(artifactId: artifactId).toJson(),
    );
    return [
      for (final item in jsonValueList(result, r'$'))
        ArtifactComment.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  /// 添加评论。
  Future<ArtifactComment> addArtifactComment(
    ArtifactCommentAddParams params,
  ) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.artifactsCommentsAdd,
      params.toJson(),
    );
    return ArtifactComment.fromJson(jsonValueMap(result, r'$.commentsAdd'));
  }

  /// 解决一条评论。
  Future<ArtifactComment> resolveArtifactComment(
    ArtifactCommentResolveParams params,
  ) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.artifactsCommentsResolve,
      params.toJson(),
    );
    return ArtifactComment.fromJson(jsonValueMap(result, r'$.commentsResolve'));
  }

  /// 导出制品为文件。
  Future<ArtifactExportResult> exportArtifact(
    ArtifactExportParams params,
  ) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.artifactsExport,
      params.toJson(),
    );
    return ArtifactExportResult.fromJson(
      jsonValueMap(result, r'$.artifactsExport'),
    );
  }

  /// 发布制品。
  Future<ArtifactPublishResult> publishArtifact(
    ArtifactPublishParams params,
  ) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.artifactsPublish,
      params.toJson(),
    );
    return ArtifactPublishResult.fromJson(
      jsonValueMap(result, r'$.artifactsPublish'),
    );
  }

  /// 取消发布。
  Future<void> unpublishArtifact(String id) async {
    if (!isConnected) throw StateError('未连接 daemon');
    await _connection.request(
      HostMethods.artifactsUnpublish,
      ArtifactIdParams(id: id).toJson(),
    );
  }

  Future<Object?> _extensionRequest(
    String method,
    Map<String, Object?> params,
  ) async {
    if (!isConnected) throw StateError('未连接 daemon');
    return _connection.request(method, params);
  }

  Future<List<PluginInfo>> listPlugins() async {
    final result = await _extensionRequest(HostMethods.pluginsList, const {});
    return [
      for (final item in jsonValueList(result, r'$'))
        PluginInfo.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  Future<PluginInfo> installPlugin(String path) async {
    final result = await _extensionRequest(
      HostMethods.pluginsInstall,
      PluginInstallParams(path: path).toJson(),
    );
    return PluginInfo.fromJson(jsonValueMap(result, r'$.pluginsInstall'));
  }

  Future<PluginInfo> setPluginEnabled(String id, bool enabled) async {
    final result = await _extensionRequest(
      HostMethods.pluginsSetEnabled,
      PluginSetEnabledParams(id: id, enabled: enabled).toJson(),
    );
    return PluginInfo.fromJson(jsonValueMap(result, r'$.pluginsSetEnabled'));
  }

  Future<void> uninstallPlugin(String id) async {
    await _extensionRequest(
      HostMethods.pluginsUninstall,
      ExtensionIdParams(id: id).toJson(),
    );
  }

  Future<List<SkillInfo>> listSkills() async {
    final result = await _extensionRequest(HostMethods.skillsList, const {});
    return [
      for (final item in jsonValueList(result, r'$'))
        SkillInfo.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  Future<SkillInfo> createSkill(SkillCreateParams params) async {
    final result = await _extensionRequest(
      HostMethods.skillsCreate,
      params.toJson(),
    );
    return SkillInfo.fromJson(jsonValueMap(result, r'$.skillsCreate'));
  }

  Future<SkillInfo> updateSkill(SkillUpdateParams params) async {
    final result = await _extensionRequest(
      HostMethods.skillsUpdate,
      params.toJson(),
    );
    return SkillInfo.fromJson(jsonValueMap(result, r'$.skillsUpdate'));
  }

  Future<void> deleteSkill(String id) async {
    await _extensionRequest(
      HostMethods.skillsDelete,
      ExtensionIdParams(id: id).toJson(),
    );
  }

  Future<List<McpServerInfo>> listMcpServers() async {
    final result = await _extensionRequest(HostMethods.mcpList, const {});
    return [
      for (final item in jsonValueList(result, r'$'))
        McpServerInfo.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  Future<McpServerInfo> createMcpServer(McpServerCreateParams params) async {
    final result = await _extensionRequest(
      HostMethods.mcpCreate,
      params.toJson(),
    );
    return McpServerInfo.fromJson(jsonValueMap(result, r'$.mcpCreate'));
  }

  Future<McpServerInfo> updateMcpServer(McpServerUpdateParams params) async {
    final result = await _extensionRequest(
      HostMethods.mcpUpdate,
      params.toJson(),
    );
    return McpServerInfo.fromJson(jsonValueMap(result, r'$.mcpUpdate'));
  }

  Future<void> deleteMcpServer(String id) async {
    await _extensionRequest(
      HostMethods.mcpDelete,
      ExtensionIdParams(id: id).toJson(),
    );
  }

  Future<List<BotInfo>> listBots() async {
    final result = await _extensionRequest(HostMethods.botsList, const {});
    return [
      for (final item in jsonValueList(result, r'$'))
        BotInfo.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  Future<BotInfo> createBot(BotCreateParams params) async {
    final result = await _extensionRequest(
      HostMethods.botsCreate,
      params.toJson(),
    );
    return BotInfo.fromJson(jsonValueMap(result, r'$.botsCreate'));
  }

  Future<BotInfo> updateBot(BotUpdateParams params) async {
    final result = await _extensionRequest(
      HostMethods.botsUpdate,
      params.toJson(),
    );
    return BotInfo.fromJson(jsonValueMap(result, r'$.botsUpdate'));
  }

  Future<void> deleteBot(String id) async {
    await _extensionRequest(
      HostMethods.botsDelete,
      ExtensionIdParams(id: id).toJson(),
    );
  }

  Future<List<MarketplaceItem>> listMarketplace() async {
    final result = await _extensionRequest(
      HostMethods.marketplaceList,
      const {},
    );
    return [
      for (final item in jsonValueList(result, r'$'))
        MarketplaceItem.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  Future<MarketplaceInstallResult> installMarketplaceItem(String id) async {
    final result = await _extensionRequest(
      HostMethods.marketplaceInstall,
      MarketplaceInstallParams(id: id).toJson(),
    );
    return MarketplaceInstallResult.fromJson(
      jsonValueMap(result, r'$.marketplaceInstall'),
    );
  }

  /// 列出内置工具及本机可用状态。
  Future<List<BuiltinToolInfo>> listTools() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(HostMethods.toolsList, const {});
    return [
      for (final item in jsonValueList(result, r'$'))
        BuiltinToolInfo.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  Future<BrowserPage> browserNavigate(String url) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.browserNavigate,
      BrowserNavigateParams(url: url).toJson(),
    );
    return BrowserPage.fromJson(jsonValueMap(result, r'$.browser'));
  }

  Future<BrowserPage> browserClick(String target) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.browserClick,
      BrowserClickParams(target: target).toJson(),
    );
    return BrowserPage.fromJson(jsonValueMap(result, r'$.browser'));
  }

  Future<BrowserPage> browserBack() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(HostMethods.browserBack, const {});
    return BrowserPage.fromJson(jsonValueMap(result, r'$.browser'));
  }

  Future<BrowserPage> browserSnapshot() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.browserSnapshot,
      const {},
    );
    return BrowserPage.fromJson(jsonValueMap(result, r'$.browser'));
  }

  Future<List<DeviceInfo>> listDevices() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(HostMethods.devicesList, const {});
    return [
      for (final item in jsonValueList(result, r'$'))
        DeviceInfo.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  Future<ComputerScreenshotResult> computerScreenshot() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.computerScreenshot,
      const {},
    );
    return ComputerScreenshotResult.fromJson(
      jsonValueMap(result, r'$.computer'),
    );
  }

  /// 配置自建 relay（传空地址切回局域网直连）。
  Future<RemoteStatus> configureRemote({
    String? relayUrl,
    String? relayToken,
  }) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.remoteConfigure,
      RemoteConfigureParams(
        relayUrl: relayUrl,
        relayToken: relayToken,
      ).toJson(),
    );
    return RemoteStatus.fromJson(jsonValueMap(result, r'$.remoteConfigure'));
  }

  /// 下载更新文件到 daemon 的更新目录。
  Future<UpdateDownloadResult> downloadUpdate(
    String url, {
    String? fileName,
  }) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.updateDownload,
      UpdateDownloadParams(url: url, fileName: fileName).toJson(),
    );
    return UpdateDownloadResult.fromJson(
      jsonValueMap(result, r'$.updateDownload'),
    );
  }

  /// 用系统默认方式打开下载好的更新文件。
  Future<UpdateApplyResult> applyUpdate(String path) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.updateApply,
      UpdateApplyParams(path: path).toJson(),
    );
    return UpdateApplyResult.fromJson(jsonValueMap(result, r'$.updateApply'));
  }

  /// 检查是否有新版本可用。
  Future<UpdateStatus> checkForUpdates() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(HostMethods.updateCheck, const {});
    return UpdateStatus.fromJson(jsonValueMap(result, r'$.updateCheck'));
  }

  /// 保存一份问题报告并返回文件路径。
  Future<ProblemReportResult> createProblemReport(
    ProblemReportCreateParams params,
  ) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.reportsCreate,
      params.toJson(),
    );
    return ProblemReportResult.fromJson(
      jsonValueMap(result, r'$.reportsCreate'),
    );
  }

  /// 列出 SSH 远程主机目标。
  Future<List<SshTargetInfo>> listSshTargets() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.sshTargetsList,
      const {},
    );
    return [
      for (final item in jsonValueList(result, r'$'))
        SshTargetInfo.fromJson(jsonValueMap(item, r'$[]')),
    ];
  }

  /// 添加 SSH 远程主机目标。
  Future<SshTargetInfo> createSshTarget(SshTargetCreateParams params) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.sshTargetsCreate,
      params.toJson(),
    );
    return SshTargetInfo.fromJson(jsonValueMap(result, r'$.sshTargetsCreate'));
  }

  /// 删除 SSH 远程主机目标（同时关闭其隧道）。
  Future<void> deleteSshTarget(String id) async {
    if (!isConnected) throw StateError('未连接 daemon');
    await _connection.request(
      HostMethods.sshTargetsDelete,
      SshTargetIdParams(id: id).toJson(),
    );
  }

  /// 测试 SSH 连通性。
  Future<SshTestResult> testSshTarget(String id) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.sshTargetsTest,
      SshTargetIdParams(id: id).toJson(),
    );
    return SshTestResult.fromJson(jsonValueMap(result, r'$.sshTest'));
  }

  /// 打开目标对应的 SSH 本地端口转发。
  Future<SshTunnelResult> openSshTunnel(String id) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.sshTunnelOpen,
      SshTargetIdParams(id: id).toJson(),
    );
    return SshTunnelResult.fromJson(jsonValueMap(result, r'$.sshTunnel'));
  }

  /// 通过 SSH 在远端仓库部署并启动 daemon（nohup 后台运行）。
  Future<SshDeployResult> deploySshTarget(String id) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.sshDeploy,
      SshTargetIdParams(id: id).toJson(),
    );
    return SshDeployResult.fromJson(jsonValueMap(result, r'$.sshDeploy'));
  }

  /// 关闭目标对应的 SSH 隧道。
  Future<SshTunnelResult> closeSshTunnel(String id) async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.sshTunnelClose,
      SshTargetIdParams(id: id).toJson(),
    );
    return SshTunnelResult.fromJson(jsonValueMap(result, r'$.sshTunnel'));
  }

  /// 读取远程访问状态。
  Future<RemoteStatus> remoteStatus() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.remoteStatus,
      const {},
    );
    return RemoteStatus.fromJson(jsonValueMap(result, r'$.remoteStatus'));
  }

  /// 生成 LAN 配对二维码邀请。
  Future<RemotePairingOffer> createRemotePairing() async {
    if (!isConnected) throw StateError('未连接 daemon');
    final result = await _connection.request(
      HostMethods.remoteCreatePairing,
      const {},
    );
    return RemotePairingOffer.fromJson(
      jsonValueMap(result, r'$.remoteCreatePairing'),
    );
  }

  /// 取消当前待扫描的配对。
  Future<void> cancelRemotePairing() async {
    if (!isConnected) throw StateError('未连接 daemon');
    await _connection.request(HostMethods.remoteCancelPairing, const {});
  }

  /// 关闭一个窗格（至少保留一个）。
  void closePane(String key) {
    if (panes.length <= 1) return;
    final index = panes.indexWhere((pane) => pane.key == key);
    if (index < 0) return;
    final removed = panes.removeAt(index);
    final sessionId = removed.sessionId;
    if (sessionId != null && !_isSessionOpen(sessionId)) {
      _ignore(
        _connection.request(
          HostMethods.sessionsUnwatch,
          SessionIdParams(sessionId: sessionId).toJson(),
        ),
      );
    }
    if (activePaneKey == key) {
      final nextIndex = index.clamp(0, panes.length - 1);
      activePaneKey = panes[nextIndex].key;
    }
    notifyListeners();
  }

  Future<void> createSession({String? paneKey}) async {
    if (!isConnected) return;
    final target = paneByKey(paneKey) ?? activePane;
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
      await selectSession(summary.id, paneKey: target.key);
    } on Object catch (error) {
      actionError = formatPortErrorMessage(error);
      notifyListeners();
    }
  }

  /// 从当前会话分叉出新会话，优先在新窗格中打开。
  Future<void> forkSession({String? paneKey}) async {
    if (!isConnected) return;
    final target = paneByKey(paneKey) ?? activePane;
    final source = target.snapshot;
    if (source == null) return;
    actionError = null;
    try {
      final result = await _connection.request(
        HostMethods.sessionsFork,
        SessionsForkParams(sessionId: source.session.id).toJson(),
      );
      final summary = SessionSummary.fromJson(jsonValueMap(result, r'$.fork'));
      _upsertSummary(summary);
      if (panes.length < maxPanes) {
        await addPane(sessionId: summary.id);
      } else {
        await selectSession(summary.id, paneKey: target.key);
      }
    } on Object catch (error) {
      actionError = formatPortErrorMessage(error);
      notifyListeners();
    }
  }

  /// 把当前会话交接给另一个 Agent：在新窗格打开接手的新会话。
  Future<void> handoffSession(String agentId, {String? paneKey}) async {
    if (!isConnected) return;
    final target = paneByKey(paneKey) ?? activePane;
    final source = target.snapshot;
    if (source == null) return;
    actionError = null;
    try {
      final result = await _connection.request(
        HostMethods.sessionsHandoff,
        SessionsHandoffParams(
          sessionId: source.session.id,
          agentId: agentId,
        ).toJson(),
      );
      final summary = SessionSummary.fromJson(
        jsonValueMap(result, r'$.handoff'),
      );
      _upsertSummary(summary);
      if (panes.length < maxPanes) {
        await addPane(sessionId: summary.id);
      } else {
        await selectSession(summary.id, paneKey: target.key);
      }
    } on Object catch (error) {
      actionError = formatPortErrorMessage(error);
      notifyListeners();
    }
  }

  /// 把 [sessionId] 加载到指定（或活动）窗格；会话已在其他窗格时切换到那个窗格。
  Future<void> selectSession(String sessionId, {String? paneKey}) async {
    if (!isConnected) return;
    final target = paneByKey(paneKey) ?? activePane;
    final existing = _paneForSession(sessionId);
    if (existing != null && existing.key != target.key) {
      activePaneKey = existing.key;
      if (existing.snapshot == null) await _openIntoPane(existing, sessionId);
      notifyListeners();
      return;
    }
    if (existing != null && existing.key == target.key) {
      activePaneKey = target.key;
      if (target.snapshot == null) {
        await _openIntoPane(target, sessionId);
      } else {
        notifyListeners();
      }
      return;
    }
    final previous = target.sessionId;
    if (previous != null && previous != sessionId) {
      if (!_isSessionOpen(previous)) {
        _ignore(
          _connection.request(
            HostMethods.sessionsUnwatch,
            SessionIdParams(sessionId: previous).toJson(),
          ),
        );
      }
    }
    target.sessionId = sessionId;
    if (target.snapshot?.session.id != sessionId) target.snapshot = null;
    activePaneKey = target.key;
    actionError = null;
    notifyListeners();
    await _openIntoPane(target, sessionId);
  }

  Future<void> _openIntoPane(WorkbenchPane pane, String sessionId) async {
    try {
      final result = await _connection.request(
        HostMethods.sessionsOpen,
        SessionIdParams(sessionId: sessionId).toJson(),
      );
      if (pane.sessionId != sessionId) return;
      pane.snapshot = SessionSnapshot.fromJson(jsonValueMap(result, r'$.open'));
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

  WorkbenchPane? _paneForSession(String sessionId) {
    for (final pane in panes) {
      if (pane.sessionId == sessionId) return pane;
    }
    return null;
  }

  bool _isSessionOpen(String sessionId) => _paneForSession(sessionId) != null;

  /// 发送一条消息：没有当前会话时创建新会话并附带首条消息。
  Future<void> sendPrompt(String text, {String? paneKey}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !isConnected) return;
    final target = paneByKey(paneKey) ?? activePane;
    actionError = null;
    try {
      final current = target.snapshot;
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
        await selectSession(summary.id, paneKey: target.key);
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
  Future<void> respondPermission(
    String requestId,
    String optionId, {
    String? paneKey,
  }) async {
    final pane = paneByKey(paneKey);
    final sessionId = pane?.sessionId ?? snapshot?.session.id ?? '';
    await _respondPermission(
      requestId,
      PermissionsRespondParams(
        sessionId: sessionId,
        requestId: requestId,
        optionId: optionId,
      ),
    );
  }

  /// 提交结构化提问的回答。
  Future<void> respondWithAnswers(
    String requestId,
    List<QuestionAnswer> answers, {
    String? paneKey,
  }) async {
    final pane = paneByKey(paneKey);
    final sessionId = pane?.sessionId ?? snapshot?.session.id ?? '';
    await _respondPermission(
      requestId,
      PermissionsRespondParams(
        sessionId: sessionId,
        requestId: requestId,
        answers: answers,
      ),
    );
  }

  Future<void> _respondPermission(
    String requestId,
    PermissionsRespondParams params,
  ) async {
    if (params.sessionId.isEmpty) return;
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

  Future<void> cancelTurn({String? paneKey}) async {
    final pane = paneByKey(paneKey);
    final current = pane?.snapshot ?? snapshot;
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

  /// 关闭当前通知。
  void dismissNotice() {
    if (notice == null) return;
    notice = null;
    notifyListeners();
  }

  /// 打开通知对应的会话并关闭通知。
  Future<void> openNotice() async {
    final current = notice;
    if (current == null) return;
    notice = null;
    notifyListeners();
    await selectSession(current.sessionId);
  }

  void _maybeNotify(SessionSummary summary, SessionSummary? previous) {
    if (previous == null) return;
    if (summary.id == activePane.sessionId) return;
    final title = summary.title ?? '新会话';
    final waitingForPermission =
        summary.attention == SessionAttention.permission &&
        previous.attention != SessionAttention.permission;
    final justFinished =
        previous.status == SessionStatus.running &&
        summary.status == SessionStatus.ready &&
        summary.attention != SessionAttention.permission;
    if (waitingForPermission) {
      notice = WorkbenchNoticeItem(
        sessionId: summary.id,
        message: '「$title」等待你的授权',
      );
    } else if (justFinished) {
      notice = WorkbenchNoticeItem(
        sessionId: summary.id,
        message: '「$title」已完成',
      );
    }
  }

  void _onEvent(HostEvent event) {
    switch (event) {
      case SessionSummaryEvent(:final summary):
        SessionSummary? previous;
        for (final item in sessions) {
          if (item.id == summary.id) {
            previous = item;
            break;
          }
        }
        _upsertSummary(summary);
        _maybeNotify(summary, previous);
        notifyListeners();
      case SessionPatchesEvent(:final batch):
        final pane = _paneForSession(batch.sessionId);
        final current = pane?.snapshot;
        if (pane == null || current == null) break;
        if (batch.seq <= current.seq) break;
        if (batch.seq != current.seq + 1) {
          unawaited(_resync(pane, batch.sessionId));
          break;
        }
        pane.snapshot = applyPatchBatch(current, batch);
        notifyListeners();
      case WorkflowRunEvent(:final run):
        _upsertWorkflowRun(run);
        notifyListeners();
      case SessionRemovedEvent(:final sessionId):
        sessions = [
          for (final summary in sessions)
            if (summary.id != sessionId) summary,
        ];
        if (notice?.sessionId == sessionId) notice = null;
        for (final pane in panes) {
          if (pane.sessionId == sessionId) {
            pane.sessionId = null;
            pane.snapshot = null;
          }
        }
        notifyListeners();
      default:
        break;
    }
  }

  Future<void> _resync(WorkbenchPane pane, String sessionId) async {
    if (_resyncing) return;
    _resyncing = true;
    try {
      await _openIntoPane(pane, sessionId);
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
