import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

void main() {
  test('round-trips workflow definitions, runs and events', () {
    final steps = const [
      WorkflowStep(id: 'a', title: '检查', prompt: '检查代码', review: true),
      WorkflowStep(id: 'b', title: '发布', prompt: '执行发布'),
    ];
    final definition = WorkflowDefinition.fromJson(
      WorkflowDefinition(
        id: 'w-1',
        name: '发布流程',
        description: '先检查再发布',
        agentId: 'fake',
        projectPath: '/tmp/p',
        steps: steps,
        createdAt: 1,
        updatedAt: 2,
      ).toJson(),
    );
    expect(definition.steps, hasLength(2));
    expect(definition.steps.first.review, isTrue);
    expect(definition.projectPath, '/tmp/p');

    final run = WorkflowRun.fromJson(
      WorkflowRun(
        id: 'wr-1',
        workflowId: 'w-1',
        name: '发布流程',
        agentId: 'fake',
        projectPath: null,
        status: WorkflowRunStatus.waitingReview,
        currentStepIndex: 0,
        steps: const [
          WorkflowStepRun(
            stepId: 'a',
            title: '检查',
            prompt: '检查代码',
            review: true,
            sessionId: 's1',
            status: 'waiting_review',
            startedAt: 1,
            finishedAt: null,
          ),
        ],
        createdAt: 1,
        updatedAt: 2,
        error: null,
      ).toJson(),
    );
    expect(run.status, WorkflowRunStatus.waitingReview);
    expect(run.steps.single.sessionId, 's1');

    final event = HostEvent.fromJson(WorkflowRunEvent(run: run).toJson());
    expect(event, isA<WorkflowRunEvent>());
    expect((event as WorkflowRunEvent).run.id, 'wr-1');

    final approve = WorkflowApproveParams.fromJson(
      const WorkflowApproveParams(runId: 'wr-1', approved: true).toJson(),
    );
    expect(approve.approved, isTrue);
  });
}
