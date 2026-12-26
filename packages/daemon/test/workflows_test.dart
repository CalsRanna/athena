import 'dart:async';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:athena_daemon/athena_daemon.dart';
import 'package:athena_fake_agent/athena_fake_agent.dart';
import 'package:test/test.dart';

Future<WorkflowRun> _waitForRun(
  WorkflowEngine engine,
  bool Function(WorkflowRun run) predicate,
  Future<void> Function() trigger,
) async {
  final done = Completer<WorkflowRun>();
  final subscription = engine.updates.listen((run) {
    if (predicate(run) && !done.isCompleted) done.complete(run);
  });
  addTearDown(subscription.cancel);
  await trigger();
  return done.future.timeout(const Duration(seconds: 2));
}

void main() {
  late Directory tempDir;
  late AgentHost host;
  late WorkflowEngine engine;
  var now = 1767225600000;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('athena-workflows-');
    now = 1767225600000;
    host = AgentHost(
      drivers: {
        'fake': FakeAgentDriver(
          agent: const FakeAgent(chunkDelay: Duration.zero),
        ),
      },
    );
    engine = WorkflowEngine(
      host: host,
      storePath: '${tempDir.path}/workflows.json',
      now: () => now,
    );
    await engine.load();
    engine.start();
  });

  tearDown(() async {
    await engine.close();
    await host.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  WorkflowCreateParams createParams({required bool reviewFirst}) =>
      WorkflowCreateParams(
        name: '发布流程',
        description: '检查后发布',
        agentId: 'fake',
        steps: [
          WorkflowStep(
            id: 'step-1',
            title: '检查',
            prompt: '检查代码',
            review: reviewFirst,
          ),
          const WorkflowStep(id: 'step-2', title: '发布', prompt: '执行发布'),
        ],
      );

  test('creates, validates, persists and reloads workflows', () async {
    final created = await engine.create(createParams(reviewFirst: true));
    expect(created.id, startsWith('w-'));
    expect(created.steps, hasLength(2));
    expect(created.steps.first.review, isTrue);

    await expectLater(
      engine.create(
        const WorkflowCreateParams(name: '空流程', agentId: 'fake', steps: []),
      ),
      throwsA(isA<HostException>()),
    );
    await expectLater(
      engine.create(
        const WorkflowCreateParams(
          name: '重复步骤',
          agentId: 'fake',
          steps: [
            WorkflowStep(id: 'a', title: 'A', prompt: 'a'),
            WorkflowStep(id: 'a', title: 'B', prompt: 'b'),
          ],
        ),
      ),
      throwsA(isA<HostException>()),
    );

    final reloaded = WorkflowEngine(
      host: host,
      storePath: '${tempDir.path}/workflows.json',
    );
    await reloaded.load();
    expect(reloaded.listDefinitions().single.name, '发布流程');
    expect(reloaded.listDefinitions().single.steps, hasLength(2));
    await reloaded.close();

    final updated = await engine.update(
      WorkflowUpdateParams(id: created.id, name: '新流程'),
    );
    expect(updated.name, '新流程');
    await engine.delete(created.id);
    expect(engine.listDefinitions(), isEmpty);
    await expectLater(engine.delete(created.id), throwsA(isA<HostException>()));
  });

  test('runs a multi-step workflow to completion automatically', () async {
    final definition = await engine.create(createParams(reviewFirst: false));

    final completed = await _waitForRun(
      engine,
      (run) => run.status == WorkflowRunStatus.completed,
      () async {
        final run = await engine.runWorkflow(definition.id);
        expect(run.steps.first.status, 'running');
      },
    );
    expect(completed.currentStepIndex, 1);
    expect(completed.steps.map((step) => step.status).toList(), [
      'completed',
      'completed',
    ]);
    expect(completed.steps.every((step) => step.sessionId != null), isTrue);
    expect(completed.error, isNull);

    final sessions = host.listSessions();
    expect(sessions, hasLength(2));
    expect(
      sessions.map((session) => session.title).toList(),
      containsAll(['发布流程 · 检查', '发布流程 · 发布']),
    );
  });

  test('pauses at a review node until approved', () async {
    final definition = await engine.create(createParams(reviewFirst: true));

    final waiting = await _waitForRun(
      engine,
      (run) => run.status == WorkflowRunStatus.waitingReview,
      () async {
        await engine.runWorkflow(definition.id);
      },
    );
    expect(waiting.steps.first.status, 'waiting_review');
    expect(waiting.steps.last.status, 'pending');
    expect(host.listSessions(), hasLength(1));

    final completed = await _waitForRun(
      engine,
      (run) => run.status == WorkflowRunStatus.completed,
      () async {
        await engine.approve(waiting.id, approved: true);
      },
    );
    expect(completed.steps.first.status, 'completed');
    expect(completed.steps.last.status, 'completed');
    expect(host.listSessions(), hasLength(2));
  });

  test('rejects a review node and cancels the run', () async {
    final definition = await engine.create(createParams(reviewFirst: true));
    final waiting = await _waitForRun(
      engine,
      (run) => run.status == WorkflowRunStatus.waitingReview,
      () async {
        await engine.runWorkflow(definition.id);
      },
    );

    final cancelled = await engine.approve(waiting.id, approved: false);
    expect(cancelled.status, WorkflowRunStatus.cancelled);
    expect(cancelled.steps.first.status, 'rejected');
    expect(cancelled.error, contains('检查'));
    expect(host.listSessions(), hasLength(1));
    await expectLater(
      engine.approve(waiting.id, approved: true),
      throwsA(isA<HostException>()),
    );
  });
}
