/// 线程条目模型（移植自 Kettu `src/shared/thread.ts` 的核心子集）。
///
/// 当前覆盖对话基础流程所需的条目种类：user、agent、thought、tool、subagent、plan、
/// notice、compaction、turn_end。其余 Kettu 专有条目（git、artifact、bot、ssh 等）在对应
/// 功能移植时再补入 [ThreadEntry.fromJson]。
library;

import '../protocol/json.dart';
import 'tool_types.dart';
import 'user_content.dart';

/// 会话状态。
enum SessionStatus {
  starting('starting'),
  authRequired('auth_required'),
  ready('ready'),
  running('running'),
  awaitingPermission('awaiting_permission'),
  failed('failed'),
  closed('closed');

  const SessionStatus(this.wireName);

  final String wireName;

  static SessionStatus fromWire(String value) => values.firstWhere(
    (status) => status.wireName == value,
    orElse: () => throw FormatException('Unknown SessionStatus: $value'),
  );
}

/// 回合结束原因。
enum StopReason {
  endTurn('end_turn'),
  maxTokens('max_tokens'),
  maxTurnRequests('max_turn_requests'),
  refusal('refusal'),
  cancelled('cancelled');

  const StopReason(this.wireName);

  final String wireName;

  static StopReason fromWire(String value) => values.firstWhere(
    (reason) => reason.wireName == value,
    orElse: () => throw FormatException('Unknown StopReason: $value'),
  );
}

/// 计划项优先级。
enum PlanPriority {
  high('high'),
  medium('medium'),
  low('low');

  const PlanPriority(this.wireName);

  final String wireName;

  static PlanPriority fromWire(String value) => values.firstWhere(
    (priority) => priority.wireName == value,
    orElse: () => throw FormatException('Unknown PlanPriority: $value'),
  );
}

/// 计划项状态。
enum PlanStatus {
  pending('pending'),
  inProgress('in_progress'),
  completed('completed');

  const PlanStatus(this.wireName);

  final String wireName;

  static PlanStatus fromWire(String value) => values.firstWhere(
    (status) => status.wireName == value,
    orElse: () => throw FormatException('Unknown PlanStatus: $value'),
  );
}

/// 计划中的一项。
class PlanItem {
  const PlanItem({
    required this.content,
    required this.priority,
    required this.status,
    this.sessionIds,
  });

  factory PlanItem.fromJson(JsonMap json) => PlanItem(
    content: jsonString(json, 'content'),
    priority: PlanPriority.fromWire(jsonString(json, 'priority')),
    status: PlanStatus.fromWire(jsonString(json, 'status')),
    sessionIds: jsonStringListOrNull(json, 'sessionIds'),
  );

  final String content;
  final PlanPriority priority;
  final PlanStatus status;
  final List<String>? sessionIds;

  JsonMap toJson() => {
    'content': content,
    'priority': priority.wireName,
    'status': status.wireName,
    ...withOptional({}, 'sessionIds', sessionIds),
  };
}

/// 提示消息的严重级别。
enum NoticeSeverity {
  info('info'),
  warning('warning'),
  error('error');

  const NoticeSeverity(this.wireName);

  final String wireName;

  static NoticeSeverity fromWire(String value) => values.firstWhere(
    (severity) => severity.wireName == value,
    orElse: () => throw FormatException('Unknown NoticeSeverity: $value'),
  );
}

/// 压缩（compaction）状态。
enum CompactionStatus {
  inProgress('in_progress'),
  completed('completed'),
  failed('failed'),
  cancelled('cancelled');

  const CompactionStatus(this.wireName);

  final String wireName;

  static CompactionStatus fromWire(String value) => values.firstWhere(
    (status) => status.wireName == value,
    orElse: () => throw FormatException('Unknown CompactionStatus: $value'),
  );
}

/// 触发压缩的来源。
enum CompactionTrigger {
  idle('idle'),
  user('user');

  const CompactionTrigger(this.wireName);

  final String wireName;

  static CompactionTrigger fromWire(String value) => values.firstWhere(
    (trigger) => trigger.wireName == value,
    orElse: () => throw FormatException('Unknown CompactionTrigger: $value'),
  );
}

/// 回合内单个模型的 token 与费用明细。
class TurnModelUsage {
  const TurnModelUsage({
    required this.model,
    required this.input,
    required this.output,
    this.reasoning,
    required this.cacheRead,
    required this.cacheWrite,
    required this.costUsd,
  });

  factory TurnModelUsage.fromJson(JsonMap json) => TurnModelUsage(
    model: jsonString(json, 'model'),
    input: jsonInt(json, 'input'),
    output: jsonInt(json, 'output'),
    reasoning: jsonIntOrNull(json, 'reasoning'),
    cacheRead: jsonInt(json, 'cacheRead'),
    cacheWrite: jsonInt(json, 'cacheWrite'),
    costUsd: jsonDoubleOrNull(json, 'costUsd'),
  );

  final String model;
  final int input;
  final int output;
  final int? reasoning;
  final int cacheRead;
  final int cacheWrite;

  /// 无已知价格时为 null。
  final double? costUsd;

  JsonMap toJson() => {
    'model': model,
    'input': input,
    'output': output,
    ...withOptional({}, 'reasoning', reasoning),
    'cacheRead': cacheRead,
    'cacheWrite': cacheWrite,
    'costUsd': costUsd,
  };
}

/// 回合聚合的用量与费用。
class TurnUsage {
  const TurnUsage({
    required this.models,
    required this.costUsd,
    this.partialCost,
    this.subscription,
    this.pricesAsOf,
  });

  factory TurnUsage.fromJson(JsonMap json) => TurnUsage(
    models: jsonList(json, 'models')
        .map(
          (item) => TurnModelUsage.fromJson(jsonValueMap(item, r'$.models[]')),
        )
        .toList(growable: false),
    costUsd: jsonDoubleOrNull(json, 'costUsd'),
    partialCost: json['partialCost'] == true ? true : null,
    subscription: jsonBoolOrNull(json, 'subscription'),
    pricesAsOf: jsonStringOrNull(json, 'pricesAsOf'),
  );

  final List<TurnModelUsage> models;

  /// 所有已定价模型的费用合计；没有任何模型有价格时为 null。
  final double? costUsd;
  final bool? partialCost;

  /// 是否运行在订阅账号上（此时 API 价格为估算）。
  final bool? subscription;
  final String? pricesAsOf;

  JsonMap toJson() => {
    'models': models.map((model) => model.toJson()).toList(),
    'costUsd': costUsd,
    if (partialCost == true) 'partialCost': true,
    ...withOptional({}, 'subscription', subscription),
    ...withOptional({}, 'pricesAsOf', pricesAsOf),
  };
}

/// 线程中的一条记录。
sealed class ThreadEntry {
  const ThreadEntry();

  factory ThreadEntry.fromJson(JsonMap json) {
    switch (json['kind']) {
      case 'user':
        return UserEntry(
          id: jsonString(json, 'id'),
          content: jsonList(json, 'content')
              .map(
                (item) =>
                    UserContent.fromJson(jsonValueMap(item, r'$.content[]')),
              )
              .toList(growable: false),
          at: jsonIntOrNull(json, 'at'),
          steered: json['steered'] == true ? true : null,
          approval: json['approval'] == true ? true : null,
          kettu: json['kettu'] == true ? true : null,
          agentRef: jsonStringOrNull(json, 'agentRef'),
          shown: json['shown'] == true ? true : null,
        );
      case 'agent':
        return AgentEntry(
          id: jsonString(json, 'id'),
          markdown: jsonString(json, 'markdown'),
          attachments: jsonList(json, 'attachments')
              .map(
                (item) =>
                    ContentRef.fromJson(jsonValueMap(item, r'$.attachments[]')),
              )
              .toList(growable: false),
          streaming: jsonBool(json, 'streaming'),
          at: jsonIntOrNull(json, 'at'),
          proactive: json['proactive'] == true ? true : null,
        );
      case 'thought':
        return ThoughtEntry(
          id: jsonString(json, 'id'),
          markdown: jsonString(json, 'markdown'),
          streaming: jsonBool(json, 'streaming'),
          durationMs: jsonIntOrNull(json, 'durationMs'),
        );
      case 'tool':
        return ToolEntry.fromJson(json);
      case 'subagent':
        return SubagentEntry(
          id: jsonString(json, 'id'),
          sessionId: jsonString(json, 'sessionId'),
        );
      case 'plan':
        return PlanEntry.fromJson(json);
      case 'notice':
        return NoticeEntry(
          id: jsonString(json, 'id'),
          severity: NoticeSeverity.fromWire(jsonString(json, 'severity')),
          title: jsonString(json, 'title'),
          description: jsonStringOrNull(json, 'description'),
          cause: jsonStringOrNull(json, 'cause'),
          model: jsonStringOrNull(json, 'model'),
          dismissed: json['dismissed'] == true ? true : null,
          restarted: json['restarted'] == true ? true : null,
          backgroundEnded: json['backgroundEnded'] == true ? true : null,
        );
      case 'compaction':
        return CompactionEntry(
          id: jsonString(json, 'id'),
          status: CompactionStatus.fromWire(jsonString(json, 'status')),
          summary: jsonString(json, 'summary'),
          trigger: jsonStringOrNull(json, 'trigger') == null
              ? null
              : CompactionTrigger.fromWire(jsonString(json, 'trigger')),
        );
      case 'turn_end':
        return TurnEndEntry(
          id: jsonString(json, 'id'),
          stopReason: StopReason.fromWire(jsonString(json, 'stopReason')),
          durationMs: jsonInt(json, 'durationMs'),
          after: jsonStringOrNull(json, 'after'),
          used: jsonIntOrNull(json, 'used'),
          usage: json['usage'] == null
              ? null
              : TurnUsage.fromJson(jsonMap(json, 'usage')),
        );
      default:
        throw FormatException('Unsupported thread entry kind: ${json['kind']}');
    }
  }

  String get id;

  /// 线格式的 `kind`。
  String get kind;

  JsonMap toJson();
}

/// 用户消息。
final class UserEntry extends ThreadEntry {
  const UserEntry({
    required this.id,
    required this.content,
    this.at,
    this.steered,
    this.approval,
    this.kettu,
    this.agentRef,
    this.shown,
  });

  @override
  final String id;

  @override
  String get kind => 'user';

  final List<UserContent> content;

  /// 发送或开始的时间；仅实时消息携带，回放不带。
  final int? at;

  /// 发送到进行中的回合，而不是开启新回合。
  final bool? steered;

  /// Kettu 代填的卡片回答（如批准计划），不显示为用户消息气泡。
  final bool? approval;

  /// Kettu 自己写给 Agent 的消息（工作流步骤提示等）。
  final bool? kettu;

  /// Agent 自己给这条提示的 id，用于从此消息编辑时截断 Agent 会话。
  final String? agentRef;

  /// 只展示给用户、从未发给 Agent 的消息。
  final bool? shown;

  @override
  JsonMap toJson() => {
    'kind': kind,
    'id': id,
    'content': content.map((item) => item.toJson()).toList(),
    ...withOptional({}, 'at', at),
    if (steered == true) 'steered': true,
    if (approval == true) 'approval': true,
    if (kettu == true) 'kettu': true,
    ...withOptional({}, 'agentRef', agentRef),
    if (shown == true) 'shown': true,
  };
}

/// Agent 回复。
final class AgentEntry extends ThreadEntry {
  const AgentEntry({
    required this.id,
    required this.markdown,
    required this.attachments,
    required this.streaming,
    this.at,
    this.proactive,
  });

  @override
  final String id;

  @override
  String get kind => 'agent';

  final String markdown;
  final List<ContentRef> attachments;
  final bool streaming;
  final int? at;

  /// 外部 Bot 的助手主动发言，而不是回答某条消息。
  final bool? proactive;

  @override
  JsonMap toJson() => {
    'kind': kind,
    'id': id,
    'markdown': markdown,
    'attachments': attachments.map((ref) => ref.toJson()).toList(),
    'streaming': streaming,
    ...withOptional({}, 'at', at),
    if (proactive == true) 'proactive': true,
  };
}

/// 模型的思考过程。
final class ThoughtEntry extends ThreadEntry {
  const ThoughtEntry({
    required this.id,
    required this.markdown,
    required this.streaming,
    this.durationMs,
  });

  @override
  final String id;

  @override
  String get kind => 'thought';

  final String markdown;
  final bool streaming;
  final int? durationMs;

  @override
  JsonMap toJson() => {
    'kind': kind,
    'id': id,
    'markdown': markdown,
    'streaming': streaming,
    ...withOptional({}, 'durationMs', durationMs),
  };
}

/// 工具调用。
final class ToolEntry extends ThreadEntry {
  const ToolEntry({
    required this.id,
    required this.title,
    required this.toolKind,
    required this.status,
    required this.content,
    required this.locations,
    required this.permission,
    required this.permissionResult,
    this.rawInput,
    this.description,
    this.label,
    this.question,
    this.questionEnd,
    this.planVersion,
    this.undone,
  });

  factory ToolEntry.fromJson(JsonMap json) => ToolEntry(
    id: jsonString(json, 'id'),
    title: jsonString(json, 'title'),
    toolKind: ToolKind.fromWire(jsonString(json, 'toolKind')),
    status: ToolStatus.fromWire(jsonString(json, 'status')),
    content: jsonList(json, 'content')
        .map((item) => ToolContent.fromJson(jsonValueMap(item, r'$.content[]')))
        .toList(growable: false),
    locations: jsonList(json, 'locations')
        .map(
          (item) => ToolLocation.fromJson(jsonValueMap(item, r'$.locations[]')),
        )
        .toList(growable: false),
    permission: json['permission'] == null
        ? null
        : PendingPermission.fromJson(jsonMap(json, 'permission')),
    permissionResult: PermissionResult.fromJson(json['permissionResult']),
    rawInput: jsonStringOrNull(json, 'rawInput'),
    description: jsonStringOrNull(json, 'description'),
    label: jsonStringOrNull(json, 'label'),
    question: jsonStringOrNull(json, 'question'),
    questionEnd: jsonStringOrNull(json, 'questionEnd'),
    planVersion: jsonIntOrNull(json, 'planVersion'),
    undone: json['undone'] == true ? true : null,
  );

  @override
  final String id;

  @override
  String get kind => 'tool';

  final String title;
  final ToolKind toolKind;
  final ToolStatus status;
  final List<ToolContent> content;
  final List<ToolLocation> locations;
  final PendingPermission? permission;
  final PermissionResult? permissionResult;

  /// 命令或输入原文。
  final String? rawInput;

  /// 命令用途说明（Agent 自己的话）。
  final String? description;

  /// Agent 给这项工作起的名字。
  final String? label;

  /// 工具在向用户提问时的文本。
  final String? question;

  /// 问题未回答就结束的原因：`cancelled` / `interrupted` / `replaced`。
  final String? questionEnd;

  /// 计划审批的版本号，从 1 开始。
  final int? planVersion;

  /// 该工具调用产生的文件改动已通过 turn undo 撤销。
  final bool? undone;

  @override
  JsonMap toJson() => {
    'kind': kind,
    'id': id,
    'title': title,
    'toolKind': toolKind.wireName,
    'status': status.wireName,
    'content': content.map((item) => item.toJson()).toList(),
    'locations': locations.map((location) => location.toJson()).toList(),
    'permission': permission?.toJson(),
    'permissionResult': permissionResult?.toJson(),
    ...withOptional({}, 'rawInput', rawInput),
    ...withOptional({}, 'description', description),
    ...withOptional({}, 'label', label),
    ...withOptional({}, 'question', question),
    ...withOptional({}, 'questionEnd', questionEnd),
    ...withOptional({}, 'planVersion', planVersion),
    if (undone == true) 'undone': true,
  };
}

/// Agent 在此启动的子会话。
final class SubagentEntry extends ThreadEntry {
  const SubagentEntry({required this.id, required this.sessionId});

  @override
  final String id;

  @override
  String get kind => 'subagent';

  final String sessionId;

  @override
  JsonMap toJson() => {'kind': kind, 'id': id, 'sessionId': sessionId};
}

/// 计划条目。
final class PlanEntry extends ThreadEntry {
  const PlanEntry({required this.id, required this.items, this.updatedAt});

  factory PlanEntry.fromJson(JsonMap json) => PlanEntry(
    id: jsonString(json, 'id'),
    items: jsonList(json, 'items')
        .map((item) => PlanItem.fromJson(jsonValueMap(item, r'$.items[]')))
        .toList(growable: false),
    updatedAt: jsonIntOrNull(json, 'updatedAt'),
  );

  @override
  final String id;

  @override
  String get kind => 'plan';

  final List<PlanItem> items;
  final int? updatedAt;

  @override
  JsonMap toJson() => {
    'kind': kind,
    'id': id,
    'items': items.map((item) => item.toJson()).toList(),
    ...withOptional({}, 'updatedAt', updatedAt),
  };
}

/// 提示消息条目。
final class NoticeEntry extends ThreadEntry {
  const NoticeEntry({
    required this.id,
    required this.severity,
    required this.title,
    this.description,
    this.cause,
    this.model,
    this.dismissed,
    this.restarted,
    this.backgroundEnded,
  });

  @override
  final String id;

  @override
  String get kind => 'notice';

  final NoticeSeverity severity;
  final String title;
  final String? description;

  /// 提示的成因代码（如 `agent_stopped`、`out_of_credit`、`turn_failed`）。
  final String? cause;

  /// `out_of_credit` 时回合失败所用的模型。
  final String? model;
  final bool? dismissed;
  final bool? restarted;
  final bool? backgroundEnded;

  @override
  JsonMap toJson() => {
    'kind': kind,
    'id': id,
    'severity': severity.wireName,
    'title': title,
    ...withOptional({}, 'description', description),
    ...withOptional({}, 'cause', cause),
    ...withOptional({}, 'model', model),
    if (dismissed == true) 'dismissed': true,
    if (restarted == true) 'restarted': true,
    if (backgroundEnded == true) 'backgroundEnded': true,
  };
}

/// 上下文压缩条目。
final class CompactionEntry extends ThreadEntry {
  const CompactionEntry({
    required this.id,
    required this.status,
    required this.summary,
    this.trigger,
  });

  @override
  final String id;

  @override
  String get kind => 'compaction';

  final CompactionStatus status;
  final String summary;
  final CompactionTrigger? trigger;

  @override
  JsonMap toJson() => {
    'kind': kind,
    'id': id,
    'status': status.wireName,
    'summary': summary,
    ...withOptional({}, 'trigger', trigger?.wireName),
  };
}

/// 回合结束标记。
final class TurnEndEntry extends ThreadEntry {
  const TurnEndEntry({
    required this.id,
    required this.stopReason,
    required this.durationMs,
    this.after,
    this.used,
    this.usage,
  });

  @override
  final String id;

  @override
  String get kind => 'turn_end';

  final StopReason stopReason;
  final int durationMs;

  /// 回放后用于把该条目放回时，其前一个 Agent 条目的 id。
  final String? after;

  /// 回合结束时上下文占用的 token 数。
  final int? used;
  final TurnUsage? usage;

  @override
  JsonMap toJson() => {
    'kind': kind,
    'id': id,
    'stopReason': stopReason.wireName,
    'durationMs': durationMs,
    ...withOptional({}, 'after', after),
    ...withOptional({}, 'used', used),
    ...withOptional({}, 'usage', usage?.toJson()),
  };
}
