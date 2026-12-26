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

const _snapshot = SessionSnapshot(
  session: SessionView(
    id: 's1',
    agentId: 'fake',
    projectPath: '/tmp/project',
    acpSessionId: null,
    status: SessionStatus.ready,
    title: '面板测试',
    error: null,
    turnStartedAt: null,
    turnStartUsed: null,
    createdAt: 1,
    updatedAt: 1,
    parentId: null,
    origin: SessionOrigin.user,
    queuePaused: false,
  ),
  entries: [],
  seq: 0,
  epoch: 'epoch-1',
  older: null,
  plan: null,
);

class _RemoteConnection implements DaemonConnection {
  final _events = StreamController<HostEvent>.broadcast();
  final _closed = StreamController<void>.broadcast();
  RemotePairingOffer? pairing;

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
        return _snapshot.toJson();
      case HostMethods.sessionsWatch:
        return null;
      case HostMethods.remoteStatus:
        return RemoteStatus(
          running: pairing != null,
          url: pairing == null ? null : 'http://192.168.1.5:4580',
          pairedConnections: pairing == null ? 0 : 1,
          pairing: pairing,
        ).toJson();
      case HostMethods.remoteCreatePairing:
        pairing = const RemotePairingOffer(
          id: 'pair-1',
          code: '123456',
          url: 'http://192.168.1.5:4580/?pair=pair-1#key=abc',
          expiresAt: 1767225900000,
        );
        return pairing!.toJson();
      case HostMethods.remoteCancelPairing:
        pairing = null;
        return null;
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('remote panel creates a pairing QR and cancels it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final connection = _RemoteConnection();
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

    await tester.tap(find.text('工作台面板'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('panel-tab-remote')));
    await tester.tap(find.byKey(const ValueKey('panel-tab-remote')));
    await tester.pumpAndSettle();
    expect(find.text('LAN 远程服务未启动'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('remote-create-pairing')));
    await tester.pumpAndSettle();
    expect(find.text('用手机扫码连接'), findsOneWidget);
    expect(find.text('确认码：123456'), findsOneWidget);
    expect(find.byKey(const ValueKey('remote-qr')), findsOneWidget);
    expect(find.textContaining('?pair=pair-1#key='), findsOneWidget);
    expect(connection.pairing, isNotNull);

    await tester.ensureVisible(
      find.byKey(const ValueKey('remote-cancel-pairing')),
    );
    await tester.tap(find.byKey(const ValueKey('remote-cancel-pairing')));
    await tester.pumpAndSettle();
    expect(connection.pairing, isNull);
    expect(find.text('已取消配对'), findsOneWidget);
    expect(find.byKey(const ValueKey('remote-qr')), findsNothing);
    expect(find.byKey(const ValueKey('remote-create-pairing')), findsOneWidget);
  });
}
