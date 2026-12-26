/// Agent Host 契约的首批方法、事件与参数类型（移植自 Kettu `src/shared/agent-host.ts`）。
///
/// Kettu 的 `HostContract` 有数百个方法与事件；这里先移植 M0 流式会话所需的子集：
/// `sessions.list / create / open / snapshot / watch / unwatch / prompt / cancel`
/// 与 `session.summary / session.patches / session.removed` 三个事件。
/// 其余方法随对应功能逐步补齐。
library;

import '../session/session.dart';
import '../thread/thread_patch.dart';
import '../thread/tool_types.dart';
import '../thread/user_content.dart';
import 'json.dart';
import 'workflow_contract.dart';

/// 已移植的 agent host 方法名。
abstract final class HostMethods {
  static const String agentsList = 'agents.list';
  static const String sessionsList = 'sessions.list';
  static const String sessionsCreate = 'sessions.create';
  static const String sessionsFork = 'sessions.fork';
  static const String sessionsHandoff = 'sessions.handoff';
  static const String sessionsOpen = 'sessions.open';
  static const String sessionsSnapshot = 'sessions.snapshot';
  static const String sessionsWatch = 'sessions.watch';
  static const String sessionsUnwatch = 'sessions.unwatch';
  static const String sessionsPrompt = 'sessions.prompt';
  static const String sessionsCancel = 'sessions.cancel';
  static const String permissionsRespond = 'permissions.respond';
  static const String sessionsSideQuestion = 'sessions.sideQuestion';

  // 工作台面板：文件、Git、终端。
  static const String filesList = 'files.list';
  static const String filesRead = 'files.read';
  static const String filesWrite = 'files.write';
  static const String filesSearch = 'files.search';
  static const String gitStatus = 'git.status';
  static const String gitDiff = 'git.diff';
  static const String gitPr = 'git.pr';
  static const String terminalRun = 'terminal.run';

  // 自动化：Routines。
  static const String routinesList = 'routines.list';
  static const String routinesCreate = 'routines.create';
  static const String routinesUpdate = 'routines.update';
  static const String routinesDelete = 'routines.delete';
  static const String routinesRun = 'routines.run';

  // 自动化：工作流。
  static const String workflowsList = 'workflows.list';
  static const String workflowsCreate = 'workflows.create';
  static const String workflowsUpdate = 'workflows.update';
  static const String workflowsDelete = 'workflows.delete';
  static const String workflowsRunsList = 'workflows.runs.list';
  static const String workflowsRun = 'workflows.run';
  static const String workflowsApprove = 'workflows.approve';

  // 用量与费用。
  static const String usageSummary = 'usage.summary';

  // Artifacts。
  static const String artifactsList = 'artifacts.list';
  static const String artifactsCreate = 'artifacts.create';
  static const String artifactsGet = 'artifacts.get';
  static const String artifactsUpdate = 'artifacts.update';
  static const String artifactsRevert = 'artifacts.revert';
  static const String artifactsDelete = 'artifacts.delete';
  static const String artifactsExport = 'artifacts.export';
  static const String artifactsPublish = 'artifacts.publish';
  static const String artifactsUnpublish = 'artifacts.unpublish';
  static const String artifactsCommentsList = 'artifacts.comments.list';
  static const String artifactsCommentsAdd = 'artifacts.comments.add';
  static const String artifactsCommentsResolve = 'artifacts.comments.resolve';

  // 扩展生态：插件、Skills、MCP、Bots、Marketplace。
  static const String pluginsList = 'plugins.list';
  static const String pluginsInstall = 'plugins.install';
  static const String pluginsSetEnabled = 'plugins.setEnabled';
  static const String pluginsUninstall = 'plugins.uninstall';
  static const String skillsList = 'skills.list';
  static const String skillsCreate = 'skills.create';
  static const String skillsUpdate = 'skills.update';
  static const String skillsDelete = 'skills.delete';
  static const String mcpList = 'mcp.list';
  static const String mcpCreate = 'mcp.create';
  static const String mcpUpdate = 'mcp.update';
  static const String mcpDelete = 'mcp.delete';
  static const String botsList = 'bots.list';
  static const String botsCreate = 'bots.create';
  static const String botsUpdate = 'bots.update';
  static const String botsDelete = 'bots.delete';
  static const String marketplaceList = 'marketplace.list';
  static const String marketplaceInstall = 'marketplace.install';

  // 内置工具：浏览器、设备、computer use。
  static const String toolsList = 'tools.list';
  static const String browserNavigate = 'browser.navigate';
  static const String browserClick = 'browser.click';
  static const String browserBack = 'browser.back';
  static const String browserSnapshot = 'browser.snapshot';
  static const String devicesList = 'devices.list';
  static const String computerScreenshot = 'computer.screenshot';

  // 远程访问。
  static const String remoteStatus = 'remote.status';
  static const String remoteCreatePairing = 'remote.createPairing';
  static const String remoteCancelPairing = 'remote.cancelPairing';
  static const String remoteConfigure = 'remote.configure';

  // SSH 远程主机与隧道。
  static const String sshTargetsList = 'ssh.targets.list';
  static const String sshTargetsCreate = 'ssh.targets.create';
  static const String sshTargetsDelete = 'ssh.targets.delete';
  static const String sshTargetsTest = 'ssh.targets.test';
  static const String sshTunnelOpen = 'ssh.tunnel.open';
  static const String sshTunnelClose = 'ssh.tunnel.close';
  static const String sshDeploy = 'ssh.deploy';

  // 支持与问题报告。
  static const String reportsCreate = 'reports.create';
  static const String updateCheck = 'update.check';
  static const String updateDownload = 'update.download';
  static const String updateApply = 'update.apply';
}

/// 一个可用 Agent 的概要（`agents.list` 结果项）。
class AgentInfo {
  const AgentInfo({
    required this.id,
    required this.name,
    required this.available,
    this.executable,
  });

  factory AgentInfo.fromJson(JsonMap json) => AgentInfo(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    available: jsonBool(json, 'available'),
    executable: jsonStringOrNull(json, 'executable'),
  );

  /// Agent 目录 id，如 `claude-code`、`codex`、`pi`、`antigravity`、`fake`。
  final String id;
  final String name;

  /// 本机是否已安装可运行的可执行文件。
  final bool available;

  /// 对应的可执行文件名；内置 fake Agent 为 null。
  final String? executable;

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'available': available,
    ...withOptional({}, 'executable', executable),
  };
}

/// 解码 `agents.list` 的结果（`AgentInfo[]`）。
List<AgentInfo> decodeAgentInfos(Object? value) => jsonValueList(value, r'$')
    .map((item) => AgentInfo.fromJson(jsonValueMap(item, r'$[]')))
    .toList(growable: false);

/// Host 推送给客户端的事件。
sealed class HostEvent {
  const HostEvent();

  factory HostEvent.fromJson(JsonMap json) {
    switch (json['type']) {
      case 'session.patches':
        return SessionPatchesEvent(
          batch: PatchBatch.fromJson(jsonMap(json, 'batch')),
        );
      case 'session.summary':
        return SessionSummaryEvent(
          summary: SessionSummary.fromJson(jsonMap(json, 'summary')),
          rev: jsonIntOrNull(json, 'rev'),
        );
      case 'session.removed':
        return SessionRemovedEvent(
          sessionId: jsonString(json, 'sessionId'),
          rev: jsonIntOrNull(json, 'rev'),
          prepared: json['prepared'] == true ? true : null,
        );
      case 'workflow.run':
        return WorkflowRunEvent(
          run: WorkflowRun.fromJson(jsonMap(json, 'run')),
        );
      default:
        final type = json['type'];
        return UnknownHostEvent(type: type is String ? type : '', raw: json);
    }
  }

  String get type;

  JsonMap toJson();
}

/// 会话的一批线程补丁。
final class SessionPatchesEvent extends HostEvent {
  const SessionPatchesEvent({required this.batch});

  final PatchBatch batch;

  @override
  String get type => 'session.patches';

  @override
  JsonMap toJson() => {'type': type, 'batch': batch.toJson()};
}

/// 会话摘要变化。
final class SessionSummaryEvent extends HostEvent {
  const SessionSummaryEvent({required this.summary, this.rev});

  final SessionSummary summary;
  final int? rev;

  @override
  String get type => 'session.summary';

  @override
  JsonMap toJson() => {
    'type': type,
    'summary': summary.toJson(),
    ...withOptional({}, 'rev', rev),
  };
}

/// 会话被移除。
final class SessionRemovedEvent extends HostEvent {
  const SessionRemovedEvent({required this.sessionId, this.rev, this.prepared});

  final String sessionId;
  final int? rev;

  /// 在首条消息前被丢弃的 prepared 会话。
  final bool? prepared;

  @override
  String get type => 'session.removed';

  @override
  JsonMap toJson() => {
    'type': type,
    'sessionId': sessionId,
    ...withOptional({}, 'rev', rev),
    if (prepared == true) 'prepared': true,
  };
}

/// 工作流运行状态变化。
final class WorkflowRunEvent extends HostEvent {
  const WorkflowRunEvent({required this.run});

  final WorkflowRun run;

  @override
  String get type => 'workflow.run';

  @override
  JsonMap toJson() => {'type': type, 'run': run.toJson()};
}

/// 尚未移植的事件：保留原始 JSON，客户端可以安全忽略。
final class UnknownHostEvent extends HostEvent {
  const UnknownHostEvent({required this.type, required this.raw});

  @override
  final String type;
  final JsonMap raw;

  @override
  JsonMap toJson() => raw;
}

/// `sessions.list` 参数。
class SessionsListParams {
  const SessionsListParams({
    this.projectPath,
    this.since,
    this.excludeArchived,
  });

  factory SessionsListParams.fromJson(JsonMap json) => SessionsListParams(
    projectPath: jsonStringOrNull(json, 'projectPath'),
    since: jsonIntOrNull(json, 'since'),
    excludeArchived: jsonBoolOrNull(json, 'excludeArchived'),
  );

  final String? projectPath;

  /// 传入时返回增量结果（`SessionListDelta`）。
  final int? since;
  final bool? excludeArchived;

  JsonMap toJson() => {
    ...withOptional({}, 'projectPath', projectPath),
    ...withOptional({}, 'since', since),
    ...withOptional({}, 'excludeArchived', excludeArchived),
  };
}

/// `sessions.list` 的增量结果。
class SessionListDelta {
  const SessionListDelta({
    required this.revision,
    required this.full,
    required this.changed,
    required this.removed,
  });

  factory SessionListDelta.fromJson(JsonMap json) => SessionListDelta(
    revision: jsonInt(json, 'revision'),
    full: jsonBool(json, 'full'),
    changed: jsonList(json, 'changed')
        .map(
          (item) => SessionSummary.fromJson(jsonValueMap(item, r'$.changed[]')),
        )
        .toList(growable: false),
    removed: jsonStringList(json, 'removed'),
  );

  /// 主机当前列表修订号，单调递增，客户端保存后作为下次请求的 `since`。
  final int revision;

  /// 为 true 时 `changed` 是全量列表，应整体替换本地缓存。
  final bool full;
  final List<SessionSummary> changed;
  final List<String> removed;

  JsonMap toJson() => {
    'revision': revision,
    'full': full,
    'changed': changed.map((summary) => summary.toJson()).toList(),
    'removed': removed,
  };
}

/// `sessions.create` 参数（核心子集）。
class SessionsCreateParams {
  const SessionsCreateParams({
    required this.agentId,
    required this.projectPath,
    this.parentId,
    this.options,
    this.prompt,
    this.title,
    this.language,
    this.requestId,
  });

  factory SessionsCreateParams.fromJson(JsonMap json) => SessionsCreateParams(
    agentId: jsonString(json, 'agentId'),
    projectPath: jsonStringOrNull(json, 'projectPath'),
    parentId: jsonStringOrNull(json, 'parentId'),
    options: jsonMapOrNull(json, 'options'),
    prompt: jsonListOrNull(json, 'prompt')
        ?.map((item) => UserContent.fromJson(jsonValueMap(item, r'$.prompt[]')))
        .toList(growable: false),
    title: jsonStringOrNull(json, 'title'),
    language: jsonStringOrNull(json, 'language'),
    requestId: jsonStringOrNull(json, 'requestId'),
  );

  final String agentId;

  /// 为 null 表示 No project，在新建的临时目录中开始。
  final String? projectPath;
  final String? parentId;

  /// 按选项 id 传入的初始配置值（string | boolean）。
  final Map<String, Object?>? options;

  /// 首条消息，会话启动后作为第一回合发送。
  final List<UserContent>? prompt;
  final String? title;

  /// 客户端界面的 BCP 47 语言标签，用于自动生成会话标题。
  final String? language;

  /// 客户端生成的幂等 id；重复请求返回同一会话。
  final String? requestId;

  JsonMap toJson() => {
    'agentId': agentId,
    'projectPath': projectPath,
    ...withOptional({}, 'parentId', parentId),
    ...withOptional({}, 'options', options),
    ...withOptional(
      {},
      'prompt',
      prompt?.map((content) => content.toJson()).toList(),
    ),
    ...withOptional({}, 'title', title),
    ...withOptional({}, 'language', language),
    ...withOptional({}, 'requestId', requestId),
  };
}

/// `sessions.fork` 参数：从已有会话分叉出一个继承线程记录的新会话。
class SessionsForkParams {
  const SessionsForkParams({required this.sessionId, this.title, this.prompt});

  factory SessionsForkParams.fromJson(JsonMap json) => SessionsForkParams(
    sessionId: jsonString(json, 'sessionId'),
    title: jsonStringOrNull(json, 'title'),
    prompt: jsonListOrNull(json, 'prompt')
        ?.map((item) => UserContent.fromJson(jsonValueMap(item, r'$.prompt[]')))
        .toList(growable: false),
  );

  final String sessionId;
  final String? title;

  /// 分叉后立即发送的首条消息。
  final List<UserContent>? prompt;

  JsonMap toJson() => {
    'sessionId': sessionId,
    ...withOptional({}, 'title', title),
    ...withOptional(
      {},
      'prompt',
      prompt?.map((content) => content.toJson()).toList(),
    ),
  };
}

/// `sessions.handoff` 参数：把会话交接给另一个 Agent，继承线程记录。
class SessionsHandoffParams {
  const SessionsHandoffParams({
    required this.sessionId,
    required this.agentId,
    this.prompt,
  });

  factory SessionsHandoffParams.fromJson(JsonMap json) => SessionsHandoffParams(
    sessionId: jsonString(json, 'sessionId'),
    agentId: jsonString(json, 'agentId'),
    prompt: jsonListOrNull(json, 'prompt')
        ?.map((item) => UserContent.fromJson(jsonValueMap(item, r'$.prompt[]')))
        .toList(growable: false),
  );

  final String sessionId;

  /// 接手会话的 Agent id。
  final String agentId;

  /// 交接后立即发送的首条消息。
  final List<UserContent>? prompt;

  JsonMap toJson() => {
    'sessionId': sessionId,
    'agentId': agentId,
    ...withOptional(
      {},
      'prompt',
      prompt?.map((content) => content.toJson()).toList(),
    ),
  };
}

/// `sessions.open` / `sessions.watch` / `sessions.unwatch` / `sessions.cancel` 参数。
class SessionIdParams {
  const SessionIdParams({required this.sessionId});

  factory SessionIdParams.fromJson(JsonMap json) =>
      SessionIdParams(sessionId: jsonString(json, 'sessionId'));

  final String sessionId;

  JsonMap toJson() => {'sessionId': sessionId};
}

/// `sessions.snapshot` 参数。
class SessionsSnapshotParams {
  const SessionsSnapshotParams({required this.sessionId, this.from});

  factory SessionsSnapshotParams.fromJson(JsonMap json) =>
      SessionsSnapshotParams(
        sessionId: jsonString(json, 'sessionId'),
        from: jsonIntOrNull(json, 'from'),
      );

  final String sessionId;

  /// 只取从该位置开始的条目。
  final int? from;

  JsonMap toJson() => {
    'sessionId': sessionId,
    ...withOptional({}, 'from', from),
  };
}

/// `sessions.prompt` 参数。
class SessionsPromptParams {
  const SessionsPromptParams({
    required this.sessionId,
    required this.content,
    this.language,
    this.requestId,
  });

  factory SessionsPromptParams.fromJson(JsonMap json) => SessionsPromptParams(
    sessionId: jsonString(json, 'sessionId'),
    content: jsonList(json, 'content')
        .map((item) => UserContent.fromJson(jsonValueMap(item, r'$.content[]')))
        .toList(growable: false),
    language: jsonStringOrNull(json, 'language'),
    requestId: jsonStringOrNull(json, 'requestId'),
  );

  final String sessionId;
  final List<UserContent> content;
  final String? language;
  final String? requestId;

  JsonMap toJson() => {
    'sessionId': sessionId,
    'content': content.map((item) => item.toJson()).toList(),
    ...withOptional({}, 'language', language),
    ...withOptional({}, 'requestId', requestId),
  };
}

/// `permissions.respond` 参数：回答一个待处理的权限请求。
///
/// `optionId` 选择某个选项；省略表示取消（拒绝并结束等待）；`note` 随回答附带的说明。
class PermissionsRespondParams {
  const PermissionsRespondParams({
    required this.sessionId,
    required this.requestId,
    this.optionId,
    this.note,
    this.answers,
  });

  factory PermissionsRespondParams.fromJson(JsonMap json) =>
      PermissionsRespondParams(
        sessionId: jsonString(json, 'sessionId'),
        requestId: jsonString(json, 'requestId'),
        optionId: jsonStringOrNull(json, 'optionId'),
        note: jsonStringOrNull(json, 'note'),
        answers: jsonListOrNull(json, 'answers')
            ?.map(
              (item) =>
                  QuestionAnswer.fromJson(jsonValueMap(item, r'$.answers[]')),
            )
            .toList(growable: false),
      );

  final String sessionId;
  final String requestId;
  final String? optionId;
  final String? note;
  final List<QuestionAnswer>? answers;

  JsonMap toJson() => {
    'sessionId': sessionId,
    'requestId': requestId,
    ...withOptional({}, 'optionId', optionId),
    ...withOptional({}, 'note', note),
    ...withOptional(
      {},
      'answers',
      answers?.map((answer) => answer.toJson()).toList(),
    ),
  };
}

/// 解码 `sessions.list` 的全量结果（`SessionSummary[]`）。
List<SessionSummary> decodeSessionSummaries(Object? value) =>
    jsonValueList(value, r'$')
        .map((item) => SessionSummary.fromJson(jsonValueMap(item, r'$[]')))
        .toList(growable: false);

/// 解码 `sessions.list` 的结果：有 `since` 时为增量，否则为全量列表。
Object decodeSessionsListResult(Object? value) {
  if (value is List) return decodeSessionSummaries(value);
  return SessionListDelta.fromJson(jsonValueMap(value, r'$'));
}
