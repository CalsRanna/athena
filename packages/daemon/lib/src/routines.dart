import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';

import 'discovery.dart';

/// 计算 [schedule] 在 [now] 之后的下一次触发时间（毫秒）；没有下一次时为 null。
int? nextRoutineRunMillis(
  RoutineSchedule schedule,
  int now, {
  int? previousNext,
}) {
  switch (schedule.kind) {
    case RoutineScheduleKind.once:
      final at = DateTime.tryParse(schedule.at ?? '');
      if (at == null) return null;
      final millis = at.millisecondsSinceEpoch;
      return millis > now ? millis : null;
    case RoutineScheduleKind.every:
      final minutes = schedule.minutes ?? 0;
      if (minutes <= 0) return null;
      final interval = minutes * 60 * 1000;
      if (previousNext == null) return now + interval;
      var next = previousNext + interval;
      while (next <= now) {
        next += interval;
      }
      return next;
    case RoutineScheduleKind.weekly:
      final days = schedule.days;
      final time = schedule.time;
      if (days == null || days.isEmpty || time == null) return null;
      final parts = time.split(':');
      if (parts.length != 2) return null;
      final hour = int.tryParse(parts[0]);
      final minute = int.tryParse(parts[1]);
      if (hour == null || minute == null) return null;
      final current = DateTime.fromMillisecondsSinceEpoch(now);
      for (var offset = 0; offset <= 8; offset++) {
        final candidate = DateTime(
          current.year,
          current.month,
          current.day + offset,
          hour,
          minute,
        );
        final weekday = candidate.weekday % 7;
        if (!days.contains(weekday)) continue;
        if (candidate.millisecondsSinceEpoch > now) {
          return candidate.millisecondsSinceEpoch;
        }
      }
      return null;
  }
}

/// 定时任务调度器：把 Routines 持久化到 JSON，并按计划自动创建会话。
class RoutineScheduler {
  RoutineScheduler({
    required this.host,
    String? storePath,
    int Function()? now,
    this.tickInterval = const Duration(seconds: 1),
  }) : _storePath =
           storePath ?? '${athenaHome()}${Platform.pathSeparator}routines.json',
       _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final AgentHost host;
  final String _storePath;
  final int Function() _now;
  final Duration tickInterval;
  final Map<String, Routine> _routines = {};
  Timer? _timer;
  bool _ticking = false;
  int _sequence = 0;

  int get _nowMillis => _now();

  List<Routine> list() {
    final items = _routines.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return items;
  }

  Future<void> load() async {
    _routines.clear();
    final file = File(_storePath);
    if (!await file.exists()) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      final map = jsonValueMap(decoded, 'routines.json');
      final items = jsonListOrNull(map, 'routines') ?? const [];
      for (final item in items) {
        final routine = Routine.fromJson(jsonValueMap(item, r'$.routines[]'));
        _routines[routine.id] = routine;
      }
    } on Object {
      // 文件损坏时按空列表处理，避免 daemon 无法启动。
    }
  }

  void start() {
    _timer ??= Timer.periodic(tickInterval, (_) => unawaited(tick()));
  }

  Future<void> close() async {
    _timer?.cancel();
    _timer = null;
  }

  Future<Routine> create(RoutineCreateParams params) async {
    final name = params.name.trim();
    final prompt = params.prompt.trim();
    if (name.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '任务名称不能为空');
    }
    if (prompt.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '提示词不能为空');
    }
    _validateSchedule(params.schedule);
    final now = _nowMillis;
    final id = 'r-${now.toRadixString(36)}-${++_sequence}';
    final routine = Routine(
      id: id,
      name: name,
      prompt: prompt,
      schedule: params.schedule,
      agentId: params.agentId,
      projectPath: params.projectPath,
      enabled: params.enabled,
      createdAt: now,
      updatedAt: now,
      lastRunAt: null,
      nextRunAt: params.enabled
          ? nextRoutineRunMillis(params.schedule, now)
          : null,
      lastError: null,
    );
    _routines[id] = routine;
    await _persist();
    return routine;
  }

  Future<Routine> update(RoutineUpdateParams params) async {
    final existing = _requireRoutine(params.id);
    final now = _nowMillis;
    final name = params.name?.trim();
    if (name != null && name.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '任务名称不能为空');
    }
    final prompt = params.prompt?.trim();
    if (prompt != null && prompt.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '提示词不能为空');
    }
    final schedule = params.schedule ?? existing.schedule;
    if (params.schedule != null) _validateSchedule(schedule);
    final enabled = params.enabled ?? existing.enabled;
    int? nextRunAt;
    if (enabled) {
      if (params.schedule != null || params.enabled == true) {
        nextRunAt = nextRoutineRunMillis(schedule, now);
      } else {
        nextRunAt = existing.nextRunAt;
      }
    }
    final updated = existing.copyWith(
      name: name,
      prompt: prompt,
      schedule: params.schedule,
      agentId: params.agentId,
      enabled: enabled,
      updatedAt: now,
      nextRunAt: nextRunAt,
      clearNextRunAt: !enabled,
    );
    _routines[updated.id] = updated;
    await _persist();
    return updated;
  }

  Future<void> delete(String id) async {
    _requireRoutine(id);
    _routines.remove(id);
    await _persist();
  }

  /// 立即运行一次，不改变原定的下一次触发时间。
  Future<SessionSummary> runNow(String id) async {
    final routine = _requireRoutine(id);
    final now = _nowMillis;
    try {
      final summary = await _launch(routine);
      _routines[id] = routine.copyWith(
        lastRunAt: now,
        updatedAt: now,
        lastError: null,
        clearLastError: true,
      );
      await _persist();
      return summary;
    } on Object catch (error) {
      final message = formatPortErrorMessage(error);
      _routines[id] = routine.copyWith(updatedAt: now, lastError: message);
      await _persist();
      rethrow;
    }
  }

  Future<void> tick() async {
    if (_ticking) return;
    _ticking = true;
    try {
      final now = _nowMillis;
      final due = _routines.values
          .where(
            (routine) =>
                routine.enabled &&
                routine.nextRunAt != null &&
                routine.nextRunAt! <= now,
          )
          .toList(growable: false);
      for (final routine in due) {
        if (!_routines.containsKey(routine.id)) continue;
        await _fire(routine, now);
      }
    } finally {
      _ticking = false;
    }
  }

  Future<void> _fire(Routine routine, int now) async {
    final next = nextRoutineRunMillis(
      routine.schedule,
      now,
      previousNext: routine.nextRunAt,
    );
    final once = routine.schedule.kind == RoutineScheduleKind.once;
    try {
      await _launch(routine);
      _routines[routine.id] = routine.copyWith(
        lastRunAt: now,
        updatedAt: now,
        nextRunAt: next,
        clearNextRunAt: next == null,
        enabled: once && next == null ? false : routine.enabled,
        clearLastError: true,
      );
    } on Object catch (error) {
      _routines[routine.id] = routine.copyWith(
        updatedAt: now,
        nextRunAt: next,
        clearNextRunAt: next == null,
        enabled: once && next == null ? false : routine.enabled,
        lastError: formatPortErrorMessage(error),
      );
    }
    await _persist();
  }

  Future<SessionSummary> _launch(Routine routine) => host.createSession(
    SessionsCreateParams(
      agentId: routine.agentId,
      projectPath: routine.projectPath,
      title: routine.name,
      prompt: [TextUserContent(text: routine.prompt)],
    ),
  );

  Routine _requireRoutine(String id) {
    final routine = _routines[id];
    if (routine == null) {
      throw HostException(PortErrorCode.notFound, 'No such routine: $id');
    }
    return routine;
  }

  void _validateSchedule(RoutineSchedule schedule) {
    switch (schedule.kind) {
      case RoutineScheduleKind.once:
        if (DateTime.tryParse(schedule.at ?? '') == null) {
          throw const HostException(
            PortErrorCode.invalidParams,
            '一次性任务需要有效的时间（YYYY-MM-DDTHH:mm）',
          );
        }
      case RoutineScheduleKind.every:
        final minutes = schedule.minutes;
        if (minutes == null || minutes < 5 || minutes > 720) {
          throw const HostException(
            PortErrorCode.invalidParams,
            '间隔任务需要在 5 到 720 分钟之间',
          );
        }
      case RoutineScheduleKind.weekly:
        final days = schedule.days;
        final time = schedule.time;
        if (days == null ||
            days.isEmpty ||
            days.any((day) => day < 0 || day > 6)) {
          throw const HostException(
            PortErrorCode.invalidParams,
            '每周任务需要选择有效的星期',
          );
        }
        final parts = (time ?? '').split(':');
        final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
        final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
        if (hour == null ||
            minute == null ||
            hour < 0 ||
            hour > 23 ||
            minute < 0 ||
            minute > 59) {
          throw const HostException(
            PortErrorCode.invalidParams,
            '每周任务需要有效的时间（HH:mm）',
          );
        }
    }
  }

  Future<void> _persist() async {
    final file = File(_storePath);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp-$pid');
    await temporary.writeAsString(
      jsonEncode({
        'routines': list().map((routine) => routine.toJson()).toList(),
      }),
    );
    await temporary.rename(file.path);
  }
}
