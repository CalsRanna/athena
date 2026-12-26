/// Routines（定时任务）契约：按计划自动创建会话并发送提示词。
library;

import 'json.dart';

/// 定时任务的计划类型。
enum RoutineScheduleKind {
  once('once'),
  every('every'),
  weekly('weekly');

  const RoutineScheduleKind(this.wireName);

  final String wireName;

  static RoutineScheduleKind fromWire(String value) => switch (value) {
    'once' => once,
    'every' => every,
    'weekly' => weekly,
    _ => throw FormatException('Unknown routine schedule kind: $value'),
  };
}

/// 定时任务的计划。
class RoutineSchedule {
  const RoutineSchedule.once({required this.at})
    : kind = RoutineScheduleKind.once,
      minutes = null,
      days = null,
      time = null;

  const RoutineSchedule.every({required this.minutes})
    : kind = RoutineScheduleKind.every,
      at = null,
      days = null,
      time = null;

  const RoutineSchedule.weekly({required this.days, required this.time})
    : kind = RoutineScheduleKind.weekly,
      at = null,
      minutes = null;

  const RoutineSchedule._({
    required this.kind,
    this.at,
    this.minutes,
    this.days,
    this.time,
  });

  factory RoutineSchedule.fromJson(JsonMap json) {
    final kind = RoutineScheduleKind.fromWire(jsonString(json, 'kind'));
    return RoutineSchedule._(
      kind: kind,
      at: jsonStringOrNull(json, 'at'),
      minutes: jsonIntOrNull(json, 'minutes'),
      days: jsonIntListOrNull(json, 'days'),
      time: jsonStringOrNull(json, 'time'),
    );
  }

  final RoutineScheduleKind kind;

  /// `once`：本地时间 `YYYY-MM-DDTHH:mm`。
  final String? at;

  /// `every`：间隔分钟数（5–720）。
  final int? minutes;

  /// `weekly`：星期几（0 为周日）。
  final List<int>? days;

  /// `weekly`：本地时间 `HH:mm`。
  final String? time;

  JsonMap toJson() => {
    'kind': kind.wireName,
    ...withOptional({}, 'at', at),
    ...withOptional({}, 'minutes', minutes),
    ...withOptional({}, 'days', days),
    ...withOptional({}, 'time', time),
  };
}

/// 一个定时任务。
class Routine {
  const Routine({
    required this.id,
    required this.name,
    required this.prompt,
    required this.schedule,
    required this.agentId,
    required this.projectPath,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
    required this.lastRunAt,
    required this.nextRunAt,
    required this.lastError,
  });

  factory Routine.fromJson(JsonMap json) => Routine(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    prompt: jsonString(json, 'prompt'),
    schedule: RoutineSchedule.fromJson(jsonMap(json, 'schedule')),
    agentId: jsonString(json, 'agentId'),
    projectPath: jsonStringOrNull(json, 'projectPath'),
    enabled: jsonBool(json, 'enabled'),
    createdAt: jsonInt(json, 'createdAt'),
    updatedAt: jsonInt(json, 'updatedAt'),
    lastRunAt: jsonIntOrNull(json, 'lastRunAt'),
    nextRunAt: jsonIntOrNull(json, 'nextRunAt'),
    lastError: jsonStringOrNull(json, 'lastError'),
  );

  final String id;
  final String name;
  final String prompt;
  final RoutineSchedule schedule;
  final String agentId;
  final String? projectPath;
  final bool enabled;
  final int createdAt;
  final int updatedAt;
  final int? lastRunAt;
  final int? nextRunAt;
  final String? lastError;

  Routine copyWith({
    String? name,
    String? prompt,
    RoutineSchedule? schedule,
    String? agentId,
    String? projectPath,
    bool? enabled,
    int? updatedAt,
    int? lastRunAt,
    int? nextRunAt,
    bool clearNextRunAt = false,
    String? lastError,
    bool clearLastError = false,
  }) => Routine(
    id: id,
    name: name ?? this.name,
    prompt: prompt ?? this.prompt,
    schedule: schedule ?? this.schedule,
    agentId: agentId ?? this.agentId,
    projectPath: projectPath ?? this.projectPath,
    enabled: enabled ?? this.enabled,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastRunAt: lastRunAt ?? this.lastRunAt,
    nextRunAt: clearNextRunAt ? null : (nextRunAt ?? this.nextRunAt),
    lastError: clearLastError ? null : (lastError ?? this.lastError),
  );

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'prompt': prompt,
    'schedule': schedule.toJson(),
    'agentId': agentId,
    ...withOptional({}, 'projectPath', projectPath),
    'enabled': enabled,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    ...withOptional({}, 'lastRunAt', lastRunAt),
    ...withOptional({}, 'nextRunAt', nextRunAt),
    ...withOptional({}, 'lastError', lastError),
  };
}

/// `routines.create` 参数。
class RoutineCreateParams {
  const RoutineCreateParams({
    required this.name,
    required this.prompt,
    required this.schedule,
    required this.agentId,
    this.projectPath,
    this.enabled = true,
  });

  factory RoutineCreateParams.fromJson(JsonMap json) => RoutineCreateParams(
    name: jsonString(json, 'name'),
    prompt: jsonString(json, 'prompt'),
    schedule: RoutineSchedule.fromJson(jsonMap(json, 'schedule')),
    agentId: jsonString(json, 'agentId'),
    projectPath: jsonStringOrNull(json, 'projectPath'),
    enabled: json['enabled'] != false,
  );

  final String name;
  final String prompt;
  final RoutineSchedule schedule;
  final String agentId;
  final String? projectPath;
  final bool enabled;

  JsonMap toJson() => {
    'name': name,
    'prompt': prompt,
    'schedule': schedule.toJson(),
    'agentId': agentId,
    ...withOptional({}, 'projectPath', projectPath),
    if (!enabled) 'enabled': false,
  };
}

/// `routines.update` 参数：只修改提供的字段。
class RoutineUpdateParams {
  const RoutineUpdateParams({
    required this.id,
    this.name,
    this.prompt,
    this.schedule,
    this.agentId,
    this.enabled,
  });

  factory RoutineUpdateParams.fromJson(JsonMap json) => RoutineUpdateParams(
    id: jsonString(json, 'id'),
    name: jsonStringOrNull(json, 'name'),
    prompt: jsonStringOrNull(json, 'prompt'),
    schedule: json['schedule'] == null
        ? null
        : RoutineSchedule.fromJson(jsonMap(json, 'schedule')),
    agentId: jsonStringOrNull(json, 'agentId'),
    enabled: jsonBoolOrNull(json, 'enabled'),
  );

  final String id;
  final String? name;
  final String? prompt;
  final RoutineSchedule? schedule;
  final String? agentId;
  final bool? enabled;

  JsonMap toJson() => {
    'id': id,
    ...withOptional({}, 'name', name),
    ...withOptional({}, 'prompt', prompt),
    ...withOptional({}, 'schedule', schedule?.toJson()),
    ...withOptional({}, 'agentId', agentId),
    ...withOptional({}, 'enabled', enabled),
  };
}

/// `routines.delete` / `routines.run` 参数。
class RoutineIdParams {
  const RoutineIdParams({required this.id});

  factory RoutineIdParams.fromJson(JsonMap json) =>
      RoutineIdParams(id: jsonString(json, 'id'));

  final String id;

  JsonMap toJson() => {'id': id};
}
