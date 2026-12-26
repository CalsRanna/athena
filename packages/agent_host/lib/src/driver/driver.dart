import 'dart:async';

import 'package:athena_core/athena_core.dart';

import 'executable.dart';

/// 驱动发出的一条流式事件（与线程条目映射解耦）。
sealed class DriverEvent {
  const DriverEvent();
}

/// 思考文本增量。
final class DriverThoughtDelta extends DriverEvent {
  const DriverThoughtDelta(this.text);

  final String text;
}

/// 回复文本增量。
final class DriverTextDelta extends DriverEvent {
  const DriverTextDelta(this.text);

  final String text;
}

/// 一次工具调用开始。
final class DriverToolStarted extends DriverEvent {
  const DriverToolStarted({
    required this.id,
    required this.title,
    required this.toolKind,
    this.rawInput,
  });

  final String id;
  final String title;
  final ToolKind toolKind;
  final String? rawInput;
}

/// 工具调用状态或输出更新。
final class DriverToolUpdated extends DriverEvent {
  const DriverToolUpdated({
    required this.id,
    this.status,
    this.content,
    this.title,
  });

  final String id;
  final ToolStatus? status;
  final List<ToolContent>? content;
  final String? title;
}

/// 计划更新。
final class DriverPlanUpdated extends DriverEvent {
  const DriverPlanUpdated(this.items);

  final List<PlanItem> items;
}

/// 驱动请求用户批准一次操作（工具调用/命令/文件修改）。
final class DriverPermissionRequested extends DriverEvent {
  const DriverPermissionRequested({
    required this.requestId,
    required this.toolId,
    required this.title,
    required this.options,
    this.toolKind,
    this.rawInput,
    this.reason,
    this.questions,
  });

  /// 本次权限请求的 id，回答时原样传回。
  final String requestId;

  /// 对应的工具调用 id（用于把权限卡挂到工具条目上）；为空时由 host 生成条目。
  final String toolId;

  final String title;
  final ToolKind? toolKind;
  final String? rawInput;
  final String? reason;
  final List<PermissionOption> options;

  /// 结构化提问的问题列表；存在时由用户逐题作答而不是选择允许/拒绝选项。
  final List<PendingQuestion>? questions;
}

/// 驱动内的错误（转成提示条目显示，不直接结束回合）。
final class DriverError extends DriverEvent {
  const DriverError(this.message);

  final String message;
}

/// 回合的用量与费用（Agent 在回合末尾上报）。
final class DriverUsage extends DriverEvent {
  const DriverUsage(this.usage);

  final TurnUsage usage;
}

/// 回合结束。
final class DriverTurnEnded extends DriverEvent {
  const DriverTurnEnded({this.stopReason = StopReason.endTurn});

  final StopReason stopReason;
}

/// 一次用户输入的回合内容。
class AgentTurnInput {
  const AgentTurnInput({required this.text, required this.content});

  final String text;
  final List<UserContent> content;
}

/// 用户对权限请求的回答。
class PermissionAnswer {
  const PermissionAnswer({this.optionId, this.note, this.answers});

  /// 选中的 [PermissionOption.id]；null 表示取消。
  final String? optionId;

  /// 随回答附带的说明（例如拒绝原因、计划修改意见）。
  final String? note;

  /// 结构化提问的回答。
  final List<QuestionAnswer>? answers;
}

/// 一个已启动的 Agent 会话（驱动 + 工作目录）。
abstract class AgentSession {
  /// Agent 自己的会话 id（如 Claude 的 session_id、Codex 的 thread id）。
  String? get agentSessionId;

  /// 运行一个回合；取消订阅或调用 [cancel] 停止。
  Stream<DriverEvent> runTurn(AgentTurnInput input);

  /// 请求取消正在运行的回合。
  Future<void> cancel();

  /// 回答驱动先前发出的 [DriverPermissionRequested]。
  Future<void> respondPermission(String requestId, PermissionAnswer answer);

  /// 结束会话并释放子进程等资源。
  Future<void> dispose();
}

/// Agent 驱动：按 agent id 启动真实或假的 Agent 会话。
abstract class AgentDriver {
  String get id;
  String get name;

  /// 可执行文件名；内置驱动（fake）为 null。
  String? get executable;

  bool get isAvailable =>
      executable == null || findExecutable(executable!) != null;

  /// 在 [cwd] 中启动一个会话；[environment] 为附加到进程环境的键值（插件注入）。
  Future<AgentSession> start({
    required String cwd,
    Map<String, String>? environment,
  });
}
