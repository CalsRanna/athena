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

SessionSummary _summary() => const SessionSummary(
  id: 's1',
  agentId: 'fake',
  projectPath: '/tmp/project',
  scratch: false,
  title: 'Diff 测试',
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

SessionSnapshot _snapshot() => SessionSnapshot(
  session: const SessionView(
    id: 's1',
    agentId: 'fake',
    projectPath: '/tmp/project',
    acpSessionId: null,
    status: SessionStatus.ready,
    title: 'Diff 测试',
    error: null,
    turnStartedAt: null,
    turnStartUsed: null,
    createdAt: 1,
    updatedAt: 1,
    parentId: null,
    origin: SessionOrigin.user,
    queuePaused: false,
  ),
  entries: const [
    ToolEntry(
      id: 'd1',
      title: 'Edit file',
      toolKind: ToolKind.edit,
      status: ToolStatus.completed,
      content: [
        DiffToolContent(path: 'lib/a.dart', oldText: 'old\n', newText: 'new\n'),
      ],
      locations: [],
      permission: null,
      permissionResult: null,
    ),
    ToolEntry(
      id: 'd2',
      title: '修改文件',
      toolKind: ToolKind.edit,
      status: ToolStatus.completed,
      content: [
        MarkdownToolContent(
          markdown: 'b.txt\n@@ -1 +1 @@\n-unified_old\n+unified_new',
        ),
      ],
      locations: [],
      permission: null,
      permissionResult: null,
    ),
  ],
  seq: 1,
  epoch: 'epoch-1',
  older: null,
  plan: null,
);

class _DiffConnection implements DaemonConnection {
  final _events = StreamController<HostEvent>.broadcast();
  final _closed = StreamController<void>.broadcast();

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
        return [_summary().toJson()];
      case HostMethods.sessionsOpen:
        return _snapshot().toJson();
      case HostMethods.sessionsWatch:
        return null;
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('diff panel lists session file changes and toggles', (
    tester,
  ) async {
    final controller = WorkbenchController(
      connection: _DiffConnection(),
      locateDaemon: () async => _endpoint,
      pickProject: () async => null,
    );
    addTearDown(controller.dispose);

    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Diff (2)'), findsOneWidget);
    expect(find.text('Diff 审查'), findsNothing);

    await tester.tap(find.text('Diff (2)'));
    await tester.pumpAndSettle();

    expect(find.text('Diff 审查'), findsOneWidget);
    expect(find.text('2 处改动'), findsOneWidget);
    expect(find.text('lib/a.dart'), findsWidgets);
    expect(find.text('- old'), findsWidgets);
    expect(find.text('+ new'), findsWidgets);
    expect(find.text('b.txt'), findsWidgets);
    expect(find.text('-unified_old'), findsWidgets);
    expect(find.text('+unified_new'), findsWidgets);

    await tester.tap(find.text('隐藏 Diff'));
    await tester.pumpAndSettle();
    expect(find.text('Diff 审查'), findsNothing);
    expect(find.text('Diff (2)'), findsOneWidget);
  });
}
