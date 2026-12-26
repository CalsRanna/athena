import 'dart:async';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/main.dart';
import 'package:athena_desktop/src/daemon_client.dart';
import 'package:athena_desktop/src/workbench_controller.dart';
import 'package:athena_desktop/ui/athena_workbench_page.dart';
import 'package:flutter_test/flutter_test.dart';

const _endpoint = DaemonEndpoint(
  host: '127.0.0.1',
  port: 4567,
  token: 'token',
  pid: 1,
);

SessionSummary _summary() => const SessionSummary(
  id: 's1',
  agentId: 'fake',
  projectPath: '/tmp/project',
  scratch: false,
  title: '审批测试',
  status: SessionStatus.running,
  attention: SessionAttention.permission,
  permissionCount: 1,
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

SessionSnapshot _snapshot() => SessionSnapshot(
  session: const SessionView(
    id: 's1',
    agentId: 'fake',
    projectPath: '/tmp/project',
    acpSessionId: null,
    status: SessionStatus.running,
    title: '审批测试',
    error: null,
    turnStartedAt: 1,
    turnStartUsed: null,
    createdAt: 1,
    updatedAt: 1,
    parentId: null,
    origin: SessionOrigin.user,
    queuePaused: false,
  ),
  entries: const [
    ToolEntry(
      id: 'e1',
      title: '执行命令',
      toolKind: ToolKind.execute,
      status: ToolStatus.inProgress,
      content: [],
      locations: [],
      permission: PendingPermission(
        requestId: 'req-1',
        options: [
          PermissionOption(
            id: 'allow-1',
            name: '允许一次',
            kind: PermissionKind.allowOnce,
          ),
          PermissionOption(
            id: 'reject-1',
            name: '拒绝',
            kind: PermissionKind.rejectOnce,
          ),
        ],
      ),
      permissionResult: null,
      rawInput: 'rm -rf /tmp/foo',
    ),
  ],
  seq: 1,
  epoch: 'epoch-1',
  older: null,
  plan: null,
);

SessionSnapshot _questionSnapshot() => SessionSnapshot(
  session: const SessionView(
    id: 's1',
    agentId: 'claude-code',
    projectPath: '/tmp/project',
    acpSessionId: null,
    status: SessionStatus.running,
    title: '提问测试',
    error: null,
    turnStartedAt: 1,
    turnStartUsed: null,
    createdAt: 1,
    updatedAt: 1,
    parentId: null,
    origin: SessionOrigin.user,
    queuePaused: false,
  ),
  entries: const [
    ToolEntry(
      id: 'e-q',
      title: 'AskUserQuestion',
      toolKind: ToolKind.think,
      status: ToolStatus.inProgress,
      content: [],
      locations: [],
      permission: PendingPermission(
        requestId: 'req-q',
        options: [],
        questions: [
          PendingQuestion(
            header: '确认',
            question: '继续吗？',
            multiSelect: false,
            options: [
              QuestionOption(label: '是', description: '继续执行'),
              QuestionOption(label: '否', description: '停止执行'),
            ],
            allowsText: false,
            secret: false,
          ),
        ],
      ),
      permissionResult: null,
    ),
  ],
  seq: 1,
  epoch: 'epoch-1',
  older: null,
  plan: null,
);

class _ApprovalConnection implements DaemonConnection {
  _ApprovalConnection({SessionSnapshot? snapshot})
    : snapshot = snapshot ?? _snapshot();

  final SessionSnapshot snapshot;
  final _events = StreamController<HostEvent>.broadcast();
  final _closed = StreamController<void>.broadcast();
  final List<(String, Object?)> requests = [];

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
    requests.add((method, params));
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
        return [_summary().toJson()];
      case HostMethods.sessionsOpen:
        return snapshot.toJson();
      case HostMethods.sessionsWatch:
        return null;
      case HostMethods.permissionsRespond:
        return null;
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('approval card marks risky commands and sends the answer', (
    tester,
  ) async {
    final connection = _ApprovalConnection();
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

    expect(find.text('需要你的授权'), findsOneWidget);
    expect(find.text('高风险命令'), findsOneWidget);
    expect(find.text('检测到高风险操作，请确认后再执行。'), findsOneWidget);
    expect(find.text('允许一次'), findsOneWidget);
    expect(find.text('拒绝'), findsOneWidget);

    await tester.tap(find.text('允许一次'));
    await tester.pumpAndSettle();

    final respond = connection.requests.lastWhere(
      (request) => request.$1 == HostMethods.permissionsRespond,
    );
    final params = respond.$2! as Map<String, Object?>;
    expect(params['sessionId'], 's1');
    expect(params['requestId'], 'req-1');
    expect(params['optionId'], 'allow-1');
  });

  testWidgets('question card collects an answer and submits it', (
    tester,
  ) async {
    final connection = _ApprovalConnection(snapshot: _questionSnapshot());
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

    expect(find.text('需要你的回答'), findsOneWidget);
    expect(find.text('继续吗？'), findsOneWidget);
    expect(find.text('是'), findsOneWidget);
    expect(find.text('否'), findsOneWidget);
    expect(find.text('提交回答'), findsOneWidget);

    await tester.tap(find.text('是'));
    await tester.pump();
    await tester.tap(find.text('提交回答'));
    await tester.pumpAndSettle();

    final respond = connection.requests.lastWhere(
      (request) => request.$1 == HostMethods.permissionsRespond,
    );
    final params = respond.$2! as Map<String, Object?>;
    expect(params['sessionId'], 's1');
    expect(params['requestId'], 'req-q');
    expect(params['answers'], [
      {
        'question': 0,
        'choices': [0],
      },
    ]);
  });
}
