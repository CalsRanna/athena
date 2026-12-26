/// 会话摘要与会话视图（移植自 Kettu `src/shared/agent-host.ts` 与 `thread.ts` 的核心子集）。
library;

import '../protocol/json.dart';
import '../thread/thread_entry.dart';

/// 会话对用户的注意状态。
enum SessionAttention {
  none('none'),
  permission('permission'),
  unread('unread'),
  error('error');

  const SessionAttention(this.wireName);

  final String wireName;

  static SessionAttention fromWire(String value) => values.firstWhere(
    (attention) => attention.wireName == value,
    orElse: () => throw FormatException('Unknown SessionAttention: $value'),
  );
}

/// 会话来源。
enum SessionOrigin {
  user('user'),
  subagent('subagent'),
  routine('routine'),
  task('task'),
  botMain('bot_main'),
  botWork('bot_work');

  const SessionOrigin(this.wireName);

  final String wireName;

  static SessionOrigin fromWire(String value) => values.firstWhere(
    (origin) => origin.wireName == value,
    orElse: () => throw FormatException('Unknown SessionOrigin: $value'),
  );
}

/// 会话当前或最近一次失败的原因。
class SessionError {
  const SessionError({required this.message, this.detail, this.canStartOver});

  factory SessionError.fromJson(JsonMap json) => SessionError(
    message: jsonString(json, 'message'),
    detail: jsonStringOrNull(json, 'detail'),
    canStartOver: json['canStartOver'] == true ? true : null,
  );

  final String message;
  final String? detail;

  /// Agent 可能已不再持有该会话，可以重新开始对话。
  final bool? canStartOver;

  JsonMap toJson() => {
    'message': message,
    ...withOptional({}, 'detail', detail),
    if (canStartOver == true) 'canStartOver': true,
  };
}

/// 会话摘要：侧栏列表与会话列表读取的最小信息。
///
/// 目前移植核心字段；routine、task、bot、pr、worktree、swarm 等专有字段在对应功能
/// 移植时再补入。
class SessionSummary {
  const SessionSummary({
    required this.id,
    required this.agentId,
    required this.projectPath,
    required this.scratch,
    required this.title,
    required this.status,
    this.error,
    required this.attention,
    required this.permissionCount,
    required this.createdAt,
    required this.updatedAt,
    required this.parentId,
    required this.origin,
    required this.description,
    required this.missing,
    required this.branch,
    required this.pinnedAt,
    required this.archivedAt,
    required this.acpSessionId,
    required this.model,
    this.worktree,
  });

  factory SessionSummary.fromJson(JsonMap json) => SessionSummary(
    id: jsonString(json, 'id'),
    agentId: jsonString(json, 'agentId'),
    projectPath: jsonString(json, 'projectPath'),
    scratch: jsonBool(json, 'scratch'),
    title: jsonStringOrNull(json, 'title'),
    status: SessionStatus.fromWire(jsonString(json, 'status')),
    error: jsonStringOrNull(json, 'error'),
    attention: SessionAttention.fromWire(jsonString(json, 'attention')),
    permissionCount: jsonInt(json, 'permissionCount'),
    createdAt: jsonInt(json, 'createdAt'),
    updatedAt: jsonInt(json, 'updatedAt'),
    parentId: jsonStringOrNull(json, 'parentId'),
    origin: SessionOrigin.fromWire(jsonString(json, 'origin')),
    description: jsonStringOrNull(json, 'description'),
    missing: jsonBool(json, 'missing'),
    branch: jsonStringOrNull(json, 'branch'),
    pinnedAt: jsonIntOrNull(json, 'pinnedAt'),
    archivedAt: jsonIntOrNull(json, 'archivedAt'),
    acpSessionId: jsonStringOrNull(json, 'acpSessionId'),
    model: jsonStringOrNull(json, 'model'),
    worktree: json['worktree'] == null
        ? null
        : SessionWorktree.fromJson(jsonMap(json, 'worktree')),
  );

  final String id;
  final String agentId;
  final String projectPath;

  /// 未选项目（No project）时从独立临时目录开始。
  final bool scratch;
  final String? title;
  final SessionStatus status;
  final String? error;
  final SessionAttention attention;
  final int permissionCount;
  final int createdAt;
  final int updatedAt;
  final String? parentId;
  final SessionOrigin origin;
  final String? description;
  final bool missing;
  final String? branch;
  final int? pinnedAt;
  final int? archivedAt;
  final String? acpSessionId;
  final String? model;

  /// 会话使用的 Git worktree；在项目目录中直接工作时为 null。
  final SessionWorktree? worktree;

  JsonMap toJson() => {
    'id': id,
    'agentId': agentId,
    'projectPath': projectPath,
    'scratch': scratch,
    'title': title,
    'status': status.wireName,
    ...withOptional({}, 'error', error),
    'attention': attention.wireName,
    'permissionCount': permissionCount,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'parentId': parentId,
    'origin': origin.wireName,
    'description': description,
    'missing': missing,
    'branch': branch,
    'pinnedAt': pinnedAt,
    'archivedAt': archivedAt,
    'acpSessionId': acpSessionId,
    'model': model,
    ...withOptional({}, 'worktree', worktree?.toJson()),
  };
}

/// 会话视图：打开会话后界面的实时状态。
///
/// 目前移植核心字段；config、commands、usage、queue、subagent、routine 等字段在
/// 对应功能移植时再补入。
class SessionView {
  const SessionView({
    required this.id,
    required this.agentId,
    required this.projectPath,
    required this.acpSessionId,
    required this.status,
    required this.title,
    required this.error,
    required this.turnStartedAt,
    required this.turnStartUsed,
    required this.createdAt,
    required this.updatedAt,
    required this.parentId,
    required this.origin,
    required this.queuePaused,
  });

  factory SessionView.fromJson(JsonMap json) => SessionView(
    id: jsonString(json, 'id'),
    agentId: jsonString(json, 'agentId'),
    projectPath: jsonString(json, 'projectPath'),
    acpSessionId: jsonStringOrNull(json, 'acpSessionId'),
    status: SessionStatus.fromWire(jsonString(json, 'status')),
    title: jsonStringOrNull(json, 'title'),
    error: json['error'] == null
        ? null
        : SessionError.fromJson(jsonMap(json, 'error')),
    turnStartedAt: jsonIntOrNull(json, 'turnStartedAt'),
    turnStartUsed: jsonDoubleOrNull(json, 'turnStartUsed'),
    createdAt: jsonInt(json, 'createdAt'),
    updatedAt: jsonInt(json, 'updatedAt'),
    parentId: jsonStringOrNull(json, 'parentId'),
    origin: SessionOrigin.fromWire(jsonString(json, 'origin')),
    queuePaused: jsonBool(json, 'queuePaused'),
  );

  final String id;
  final String agentId;
  final String projectPath;
  final String? acpSessionId;
  final SessionStatus status;
  final String? title;
  final SessionError? error;
  final int? turnStartedAt;

  /// 回合开始时的 `usage.used`，用于计算本回合增量。
  final double? turnStartUsed;
  final int createdAt;
  final int updatedAt;
  final String? parentId;
  final SessionOrigin origin;

  /// 停止、回合失败或重启后队列暂停，直到用户恢复。
  final bool queuePaused;

  JsonMap toJson() => {
    'id': id,
    'agentId': agentId,
    'projectPath': projectPath,
    'acpSessionId': acpSessionId,
    'status': status.wireName,
    'title': title,
    'error': error?.toJson(),
    'turnStartedAt': turnStartedAt,
    'turnStartUsed': turnStartUsed,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'parentId': parentId,
    'origin': origin.wireName,
    'queuePaused': queuePaused,
  };
}

/// 会话快照：会话视图加线程的最新一页。
class SessionSnapshot {
  const SessionSnapshot({
    required this.session,
    required this.entries,
    required this.seq,
    this.epoch,
    this.hostNow,
    required this.older,
    required this.plan,
  });

  factory SessionSnapshot.fromJson(JsonMap json) => SessionSnapshot(
    session: SessionView.fromJson(jsonMap(json, 'session')),
    entries: jsonList(json, 'entries')
        .map((item) => ThreadEntry.fromJson(jsonValueMap(item, r'$.entries[]')))
        .toList(growable: false),
    seq: jsonInt(json, 'seq'),
    epoch: jsonStringOrNull(json, 'epoch'),
    hostNow: jsonIntOrNull(json, 'hostNow'),
    older: jsonIntOrNull(json, 'older'),
    plan: json['plan'] == null
        ? null
        : PlanEntry.fromJson(jsonMap(json, 'plan')),
  );

  final SessionView session;
  final List<ThreadEntry> entries;
  final int seq;

  /// 主机本次启动的标识。
  final String? epoch;

  /// 取快照时主机的时钟（毫秒）。
  final int? hostNow;

  /// 指向 `entries` 之前一页的游标；已到线程开头时为 null。
  final int? older;

  /// 位于 `entries` 之前的最新计划，用于顶栏展示。
  final PlanEntry? plan;

  JsonMap toJson() => {
    'session': session.toJson(),
    'entries': entries.map((entry) => entry.toJson()).toList(),
    'seq': seq,
    ...withOptional({}, 'epoch', epoch),
    ...withOptional({}, 'hostNow', hostNow),
    'older': older,
    'plan': plan?.toJson(),
  };
}

/// 更早的一页条目。
class OlderPage {
  const OlderPage({required this.entries, required this.older});

  factory OlderPage.fromJson(JsonMap json) => OlderPage(
    entries: jsonList(json, 'entries')
        .map((item) => ThreadEntry.fromJson(jsonValueMap(item, r'$.entries[]')))
        .toList(growable: false),
    older: jsonIntOrNull(json, 'older'),
  );

  final List<ThreadEntry> entries;
  final int? older;

  JsonMap toJson() => {
    'entries': entries.map((entry) => entry.toJson()).toList(),
    'older': older,
  };
}

/// 目标位置附近的一段有界窗口。
class PageWindow {
  const PageWindow({
    required this.entries,
    required this.older,
    required this.newer,
  });

  factory PageWindow.fromJson(JsonMap json) => PageWindow(
    entries: jsonList(json, 'entries')
        .map((item) => ThreadEntry.fromJson(jsonValueMap(item, r'$.entries[]')))
        .toList(growable: false),
    older: jsonIntOrNull(json, 'older'),
    newer: jsonIntOrNull(json, 'newer'),
  );

  final List<ThreadEntry> entries;
  final int? older;

  /// 指向 `entries` 之后下一条未加载条目的游标。
  final int? newer;

  JsonMap toJson() => {
    'entries': entries.map((entry) => entry.toJson()).toList(),
    'older': older,
    'newer': newer,
  };
}

/// 会话的 Git worktree 信息（移植自 Kettu `src/shared/git.ts` 的 `SessionWorktree` 子集）。
class SessionWorktree {
  const SessionWorktree({
    required this.path,
    required this.branch,
    required this.base,
    required this.baseOid,
    this.state = 'ready',
  });

  factory SessionWorktree.fromJson(JsonMap json) => SessionWorktree(
    path: jsonString(json, 'path'),
    branch: jsonString(json, 'branch'),
    base: jsonString(json, 'base'),
    baseOid: jsonString(json, 'baseOid'),
    state: jsonStringOrNull(json, 'state') ?? 'ready',
  );

  final String path;
  final String branch;

  /// 创建时切出的引用名与提交 id。
  final String base;
  final String baseOid;
  final String state;

  JsonMap toJson() => {
    'path': path,
    'branch': branch,
    'base': base,
    'baseOid': baseOid,
    'state': state,
  };
}
