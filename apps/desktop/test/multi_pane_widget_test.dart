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

SessionSummary _summary(String id, String title) => SessionSummary(
  id: id,
  agentId: 'fake',
  projectPath: '/tmp/project',
  scratch: false,
  title: title,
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

SessionSnapshot _snapshot(String id, String title) => SessionSnapshot(
  session: SessionView(
    id: id,
    agentId: 'fake',
    projectPath: '/tmp/project',
    acpSessionId: null,
    status: SessionStatus.ready,
    title: title,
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

class _TwoSessionConnection implements DaemonConnection {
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
        return [_summary('s1', '会话一').toJson(), _summary('s2', '会话二').toJson()];
      case HostMethods.sessionsOpen:
        final id = (params! as Map)['sessionId'] as String;
        return _snapshot(id, id == 's1' ? '会话一' : '会话二').toJson();
      case HostMethods.sessionsWatch:
      case HostMethods.sessionsUnwatch:
        return null;
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('splits into two panes and closes one', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = WorkbenchController(
      connection: _TwoSessionConnection(),
      locateDaemon: () async => _endpoint,
      pickProject: () async => null,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(controller.panes, hasLength(1));
    expect(find.text('发送'), findsOneWidget);
    expect(find.text('关闭'), findsNothing);

    await tester.tap(find.text('+ 分屏'));
    await tester.pumpAndSettle();
    expect(controller.panes, hasLength(2));
    expect(find.text('发送'), findsNWidgets(2));
    expect(find.text('关闭'), findsNWidgets(2));

    await tester.tap(find.text('会话一').first);
    await tester.pumpAndSettle();
    expect(
      controller.panes.where((pane) => pane.sessionId != null),
      hasLength(2),
    );
    expect(find.text('会话一'), findsWidgets);
    expect(find.text('会话二'), findsWidgets);
    expect(find.text('发送'), findsNWidgets(2));
  });
}
