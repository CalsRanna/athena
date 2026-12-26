import 'dart:async';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/main.dart';
import 'package:athena_desktop/src/daemon_client.dart';
import 'package:athena_desktop/src/workbench_controller.dart';
import 'package:athena_desktop/ui/athena_workbench_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _endpoint = DaemonEndpoint(
  host: '127.0.0.1',
  port: 4567,
  token: 'token',
  pid: 1,
);

const _summary = SessionSummary(
  id: 's1',
  agentId: 'fake',
  projectPath: '/tmp/project',
  scratch: false,
  title: '面板测试',
  status: SessionStatus.ready,
  attention: SessionAttention.none,
  permissionCount: 0,
  createdAt: 1,
  updatedAt: 1,
  parentId: null,
  origin: SessionOrigin.user,
  description: null,
  missing: false,
  branch: null,
  pinnedAt: null,
  archivedAt: null,
  acpSessionId: null,
  model: null,
);

SessionSnapshot _snapshot(String id) => SessionSnapshot(
  session: SessionView(
    id: id,
    agentId: 'fake',
    projectPath: '/tmp/project',
    acpSessionId: null,
    status: SessionStatus.ready,
    title: '流程会话',
    error: null,
    turnStartedAt: null,
    turnStartUsed: null,
    createdAt: 1,
    updatedAt: 1,
    parentId: null,
    origin: SessionOrigin.user,
    queuePaused: false,
  ),
  entries: const [],
  seq: 0,
  epoch: 'epoch-1',
  older: null,
  plan: null,
);

class _WorkflowsConnection implements DaemonConnection {
  final _events = StreamController<HostEvent>.broadcast();
  final _closed = StreamController<void>.broadcast();
  final List<WorkflowDefinition> definitions = [];
  final List<WorkflowRun> runs = [];

  @override
  Stream<HostEvent> get events => _events.stream;

  @override
  Stream<void> get onClosed => _closed.stream;

  @override
  bool get isConnected => true;

  @override
  Future<void> connect(DaemonEndpoint endpoint) async {}

  @override
  Future<Object?> request(String method, Object? params) async {
    switch (method) {
      case HostMethods.agentsList:
        return [
          const AgentInfo(
            id: 'fake',
            name: 'Fake Agent',
            available: true,
          ).toJson(),
        ];
      case HostMethods.sessionsList:
        return [_summary.toJson()];
      case HostMethods.sessionsOpen:
        return _snapshot((params! as Map)['sessionId'] as String).toJson();
      case HostMethods.sessionsWatch:
        return null;
      case HostMethods.workflowsList:
        return [for (final item in definitions) item.toJson()];
      case HostMethods.workflowsCreate:
        final parsed = WorkflowCreateParams.fromJson(
          (params! as Map).cast<String, Object?>(),
        );
        final definition = WorkflowDefinition(
          id: 'w-1',
          name: parsed.name,
          description: parsed.description,
          agentId: parsed.agentId,
          projectPath: parsed.projectPath,
          steps: parsed.steps,
          createdAt: 1000,
          updatedAt: 1000,
        );
        definitions.add(definition);
        return definition.toJson();
      case HostMethods.workflowsDelete:
        final id = (params! as Map)['id'] as String;
        definitions.removeWhere((item) => item.id == id);
        return null;
      case HostMethods.workflowsRunsList:
        return [for (final item in runs) item.toJson()];
      case HostMethods.workflowsRun:
        final workflowId = (params! as Map)['workflowId'] as String;
        final definition = definitions.firstWhere(
          (item) => item.id == workflowId,
        );
        final run = WorkflowRun(
          id: 'wr-1',
          workflowId: workflowId,
          name: definition.name,
          agentId: definition.agentId,
          projectPath: definition.projectPath,
          status: WorkflowRunStatus.waitingReview,
          currentStepIndex: 0,
          steps: [
            WorkflowStepRun(
              stepId: definition.steps.first.id,
              title: definition.steps.first.title,
              prompt: definition.steps.first.prompt,
              review: definition.steps.first.review,
              sessionId: 's-run',
              status: definition.steps.first.review
                  ? 'waiting_review'
                  : 'completed',
              startedAt: 1000,
              finishedAt: null,
            ),
            if (definition.steps.length > 1)
              WorkflowStepRun(
                stepId: definition.steps.last.id,
                title: definition.steps.last.title,
                prompt: definition.steps.last.prompt,
                review: definition.steps.last.review,
                sessionId: null,
                status: 'pending',
                startedAt: null,
                finishedAt: null,
              ),
          ],
          createdAt: 1000,
          updatedAt: 1000,
          error: null,
        );
        runs
          ..clear()
          ..add(run);
        return run.toJson();
      case HostMethods.workflowsApprove:
        final run = runs.single;
        final completed = run.copyWith(
          status: WorkflowRunStatus.completed,
          updatedAt: 2000,
          steps: [
            for (final step in run.steps)
              step.copyWith(status: 'completed', finishedAt: 2000),
          ],
        );
        runs
          ..clear()
          ..add(completed);
        return completed.toJson();
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('workflows tab creates a flow, pauses at review and approves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final connection = _WorkflowsConnection();
    final controller = WorkbenchController(
      connection: connection,
      locateDaemon: () async => _endpoint,
      pickProject: () async => null,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('打开右侧面板'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('panel-tab-workflows')));
    await tester.pumpAndSettle();
    expect(find.text('还没有工作流'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('workflow-name')));
    await tester.enterText(find.byKey(const ValueKey('workflow-name')), '发布流程');
    await tester.ensureVisible(
      find.byKey(const ValueKey('workflow-step-title-0')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('workflow-step-title-0')),
      '检查',
    );
    await tester.enterText(
      find.byKey(const ValueKey('workflow-step-prompt-0')),
      '检查代码',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('workflow-step-review-0')),
    );
    await tester.tap(find.byKey(const ValueKey('workflow-step-review-0')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('workflow-add-step')));
    await tester.tap(find.byKey(const ValueKey('workflow-add-step')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('workflow-step-title-1')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('workflow-step-title-1')),
      '发布',
    );
    await tester.enterText(
      find.byKey(const ValueKey('workflow-step-prompt-1')),
      '执行发布',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('workflow-create')));
    await tester.tap(find.byKey(const ValueKey('workflow-create')));
    await tester.pumpAndSettle();

    expect(connection.definitions, hasLength(1));
    expect(connection.definitions.single.name, '发布流程');
    expect(connection.definitions.single.steps.first.review, isTrue);
    expect(connection.definitions.single.steps.last.review, isFalse);
    expect(find.text('发布流程'), findsWidgets);
    expect(find.text('1. 检查'), findsOneWidget);
    expect(find.text('2. 发布'), findsOneWidget);
    expect(find.text('人工审核'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('workflow-run-w-1')));
    await tester.tap(find.byKey(const ValueKey('workflow-run-w-1')));
    await tester.pumpAndSettle();

    expect(find.text('等待审核'), findsOneWidget);
    expect(find.text('检查 · 人工审核'), findsOneWidget);
    expect(find.byKey(const ValueKey('workflow-approve-wr-1')), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('workflow-open-session-wr-1-step-1')),
    );
    await tester.pumpAndSettle();
    expect(controller.selectedSessionId, 's-run');

    await tester.ensureVisible(
      find.byKey(const ValueKey('workflow-approve-wr-1')),
    );
    await tester.tap(find.byKey(const ValueKey('workflow-approve-wr-1')));
    await tester.pumpAndSettle();
    expect(find.text('已完成'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('workflow-delete-w-1')),
    );
    await tester.tap(find.byKey(const ValueKey('workflow-delete-w-1')));
    await tester.pumpAndSettle();
    expect(connection.definitions, isEmpty);
  });
}
