import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

void main() {
  test('round-trips routine schedule and routine', () {
    final weekly = RoutineSchedule.fromJson(
      const RoutineSchedule.weekly(days: [1, 5], time: '09:30').toJson(),
    );
    expect(weekly.kind, RoutineScheduleKind.weekly);
    expect(weekly.days, [1, 5]);
    expect(weekly.time, '09:30');

    final every = RoutineSchedule.fromJson(
      const RoutineSchedule.every(minutes: 30).toJson(),
    );
    expect(every.minutes, 30);

    final once = RoutineSchedule.fromJson(
      const RoutineSchedule.once(at: '2026-01-01T08:00').toJson(),
    );
    expect(once.at, '2026-01-01T08:00');

    final routine = Routine.fromJson(
      Routine(
        id: 'r-1',
        name: '巡检',
        prompt: '检查',
        schedule: every,
        agentId: 'fake',
        projectPath: '/tmp/p',
        enabled: true,
        createdAt: 1,
        updatedAt: 2,
        lastRunAt: 3,
        nextRunAt: 4,
        lastError: null,
      ).toJson(),
    );
    expect(routine.id, 'r-1');
    expect(routine.projectPath, '/tmp/p');
    expect(routine.nextRunAt, 4);

    final update = RoutineUpdateParams.fromJson(
      const RoutineUpdateParams(id: 'r-1', enabled: false).toJson(),
    );
    expect(update.enabled, isFalse);
  });
}
