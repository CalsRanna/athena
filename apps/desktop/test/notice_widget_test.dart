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

SessionSummary _summary({
  required String id,
  required String title,
  required SessionStatus status,
}) => SessionSummary(
  id: id,
  agentId: 'fake',
  projectPath: '/tmp/project',
  scratch: false,
  title: title,
  status: status,
  attention: SessionAttention.none,
  permissionCount: 0,
  createdAt: 1,
  updatedAt: 1000,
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

final _summaries = [
  _summary(id: 's1', title: '后台会话', status: SessionStatus.ready),
  _summary(id: 's2', title: '当前会话', status: SessionStatus.ready),
];

SessionSnapshot _snapshot(String id) {
  final summary = _summaries.firstWhere((item) => item.id == id);
  return SessionSnapshot(
    session: SessionView(
      id: summary.id,
      agentId: summary.agentId,
      projectPath: summary.projectPath,
      acpSessionId: null,
      status: summary.status,
      title: summary.title,
      error: null,
      turnStartedAt: null,
      turnStartUsed: null,
      createdAt: summary.createdAt,
      updatedAt: summary.updatedAt,
      parentId: summary.parentId,
      origin: summary.origin,
      queuePaused: false,
    ),
    entries: const [],
    seq: 0,
    epoch: 'epoch-1',
    older: null,
    plan: null,
  );
}

class _NoticeConnection implements DaemonConnection {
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
        return [for (final summary in _summaries) summary.toJson()];
      case HostMethods.sessionsOpen:
        return _snapshot((params! as Map)['sessionId'] as String).toJson();
      case HostMethods.sessionsWatch:
      case HostMethods.sessionsUnwatch:
        return null;
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  void emit(HostEvent event) => _events.add(event);

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('shows a notice when a background session finishes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final connection = _NoticeConnection();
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
    expect(controller.selectedSessionId, 's2');

    connection.emit(
      SessionSummaryEvent(
        summary: _summary(
          id: 's1',
          title: '后台会话',
          status: SessionStatus.running,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('通知'), findsNothing);

    connection.emit(
      SessionSummaryEvent(
        summary: _summary(id: 's1', title: '后台会话', status: SessionStatus.ready),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('通知'), findsOneWidget);
    expect(find.text('「后台会话」已完成'), findsOneWidget);

    await tester.tap(find.text('查看'));
    await tester.pumpAndSettle();
    expect(find.text('通知'), findsNothing);
    expect(controller.selectedSessionId, 's1');
  });
}
