import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:athena_daemon/athena_daemon.dart';
import 'package:athena_fake_agent/athena_fake_agent.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late AgentHost host;
  late RoutineScheduler scheduler;
  var now = 1767225600000; // 2026-01-01T00:00:00Z

  RoutineScheduler createScheduler({String? path, int Function()? clock}) =>
      RoutineScheduler(
        host: host,
        storePath: path ?? '${tempDir.path}/routines.json',
        now: clock ?? (() => now),
        tickInterval: const Duration(hours: 1),
      );

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('athena-routines-test-');
    now = 1767225600000;
    host = AgentHost(
      drivers: {
        'fake': FakeAgentDriver(
          agent: const FakeAgent(chunkDelay: Duration.zero),
        ),
      },
    );
    scheduler = createScheduler();
    await scheduler.load();
  });

  tearDown(() async {
    await scheduler.close();
    await host.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('creates, persists and reloads routines', () async {
    final created = await scheduler.create(
      const RoutineCreateParams(
        name: '每日巡检',
        prompt: '检查仓库状态',
        schedule: RoutineSchedule.every(minutes: 15),
        agentId: 'fake',
      ),
    );
    expect(created.id, startsWith('r-'));
    expect(created.nextRunAt, now + 15 * 60 * 1000);
    expect(created.projectPath, isNull);

    final reloaded = createScheduler();
    await reloaded.load();
    final list = reloaded.list();
    expect(list, hasLength(1));
    expect(list.single.name, '每日巡检');
    expect(list.single.prompt, '检查仓库状态');
    expect(list.single.schedule.minutes, 15);
    await reloaded.close();

    await expectLater(
      scheduler.create(
        const RoutineCreateParams(
          name: '',
          prompt: 'x',
          schedule: RoutineSchedule.every(minutes: 15),
          agentId: 'fake',
        ),
      ),
      throwsA(isA<HostException>()),
    );
    await expectLater(
      scheduler.create(
        const RoutineCreateParams(
          name: 'bad',
          prompt: 'x',
          schedule: RoutineSchedule.every(minutes: 1),
          agentId: 'fake',
        ),
      ),
      throwsA(isA<HostException>()),
    );
  });

  test('fires due routines and advances the schedule', () async {
    final routine = await scheduler.create(
      const RoutineCreateParams(
        name: '巡检',
        prompt: '检查仓库状态',
        schedule: RoutineSchedule.every(minutes: 5),
        agentId: 'fake',
      ),
    );
    expect(host.listSessions(), isEmpty);

    // 未到时间不触发。
    await scheduler.tick();
    expect(host.listSessions(), isEmpty);

    now += 5 * 60 * 1000;
    await scheduler.tick();

    final sessions = host.listSessions();
    expect(sessions, hasLength(1));
    expect(sessions.single.title, '巡检');
    final snapshot = host.openSession(sessions.single.id);
    expect(
      (snapshot.entries.first as UserEntry).content.single,
      isA<TextUserContent>().having((item) => item.text, 'text', '检查仓库状态'),
    );

    final updated = scheduler.list().single;
    expect(updated.lastRunAt, now);
    expect(updated.nextRunAt, routine.nextRunAt! + 5 * 60 * 1000);
    expect(updated.lastError, isNull);
  });

  test('disables a once routine after it fires', () async {
    final at = DateTime.fromMillisecondsSinceEpoch(now + 60000);
    final stamp =
        '${at.year.toString().padLeft(4, '0')}-'
        '${at.month.toString().padLeft(2, '0')}-'
        '${at.day.toString().padLeft(2, '0')}T'
        '${at.hour.toString().padLeft(2, '0')}:'
        '${at.minute.toString().padLeft(2, '0')}';
    final routine = await scheduler.create(
      RoutineCreateParams(
        name: '一次性',
        prompt: '只跑一次',
        schedule: RoutineSchedule.once(at: stamp),
        agentId: 'fake',
      ),
    );
    expect(routine.enabled, isTrue);
    expect(routine.nextRunAt, isNotNull);

    now = routine.nextRunAt! + 1;
    await scheduler.tick();

    final updated = scheduler.list().single;
    expect(updated.enabled, isFalse);
    expect(updated.nextRunAt, isNull);
    expect(host.listSessions(), hasLength(1));
  });

  test('updates, runs now and deletes routines', () async {
    final routine = await scheduler.create(
      const RoutineCreateParams(
        name: '巡检',
        prompt: '旧提示词',
        schedule: RoutineSchedule.every(minutes: 10),
        agentId: 'fake',
      ),
    );

    final disabled = await scheduler.update(
      RoutineUpdateParams(id: routine.id, enabled: false),
    );
    expect(disabled.enabled, isFalse);
    expect(disabled.nextRunAt, isNull);

    final updated = await scheduler.update(
      RoutineUpdateParams(id: routine.id, name: '新名字', enabled: true),
    );
    expect(updated.name, '新名字');
    expect(updated.nextRunAt, now + 10 * 60 * 1000);

    final summary = await scheduler.runNow(routine.id);
    expect(summary.title, '新名字');
    expect(scheduler.list().single.lastRunAt, now);
    expect(host.listSessions(), hasLength(1));

    await scheduler.delete(routine.id);
    expect(scheduler.list(), isEmpty);
    await expectLater(
      scheduler.delete(routine.id),
      throwsA(isA<HostException>()),
    );
  });

  test('weekly schedules pick the next matching weekday', () {
    final nowDate = DateTime(2026, 1, 1, 12); // 周四
    final schedule = RoutineSchedule.weekly(days: const [5], time: '09:30');
    final next = nextRoutineRunMillis(schedule, nowDate.millisecondsSinceEpoch);
    final nextDate = DateTime.fromMillisecondsSinceEpoch(next!);
    expect(nextDate.weekday, DateTime.friday);
    expect(nextDate.hour, 9);
    expect(nextDate.minute, 30);
    expect(nextDate.isAfter(nowDate), isTrue);
  });
}
