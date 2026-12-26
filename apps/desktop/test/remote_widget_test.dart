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
  String? relayUrl;
  String? relayToken;
  final List<SshTargetInfo> targets = [];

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
          running: pairing != null || relayUrl != null,
          url: relayUrl == null
              ? (pairing == null ? null : 'http://192.168.1.5:4580')
              : 'http://relay.example:4570/client',
          pairedConnections: pairing == null ? 0 : 1,
          pairing: pairing,
          relayUrl: relayUrl == null
              ? null
              : 'http://relay.example:4570/client',
        ).toJson();
      case HostMethods.remoteConfigure:
        relayUrl = (params! as Map)['relayUrl'] as String?;
        relayToken = (params as Map)['relayToken'] as String?;
        return RemoteStatus(
          running: relayUrl != null,
          url: relayUrl == null ? null : 'http://relay.example:4570/client',
          pairedConnections: 0,
          pairing: null,
          relayUrl: relayUrl == null
              ? null
              : 'http://relay.example:4570/client',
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
      case HostMethods.sshTargetsList:
        return [for (final target in targets) target.toJson()];
      case HostMethods.sshTargetsCreate:
        final map = (params! as Map).cast<String, Object?>();
        final target = SshTargetInfo(
          id: 'ssh-1',
          name: map['name']! as String,
          host: map['host']! as String,
          user: map['user'] as String?,
          sshPort: map['sshPort'] as int?,
          localPort: map['localPort']! as int,
          remotePort: map['remotePort']! as int,
          tunnelRunning: false,
          createdAt: 1,
        );
        targets.add(target);
        return target.toJson();
      case HostMethods.sshTargetsDelete:
        final id = (params! as Map)['id'] as String;
        targets.removeWhere((item) => item.id == id);
        return null;
      case HostMethods.sshTargetsTest:
        return const SshTestResult(ok: true, output: 'athena-ok').toJson();
      case HostMethods.sshDeploy:
        return const SshDeployResult(
          ok: true,
          output: 'athena-deployed',
          token: 'abc123',
        ).toJson();
      case HostMethods.sshTunnelOpen:
        final id = (params! as Map)['id'] as String;
        final index = targets.indexWhere((item) => item.id == id);
        final target = targets[index].copyWith(tunnelRunning: true);
        targets[index] = target;
        return SshTunnelResult(
          running: true,
          localPort: target.localPort,
          remotePort: target.remotePort,
        ).toJson();
      case HostMethods.sshTunnelClose:
        final id = (params! as Map)['id'] as String;
        final index = targets.indexWhere((item) => item.id == id);
        final target = targets[index].copyWith(tunnelRunning: false);
        targets[index] = target;
        return SshTunnelResult(
          running: false,
          localPort: target.localPort,
          remotePort: target.remotePort,
        ).toJson();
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

    await tester.tap(find.byTooltip('打开右侧面板'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('panel-tab-remote')));
    await tester.tap(find.byKey(const ValueKey('panel-tab-remote')));
    await tester.pumpAndSettle();
    expect(find.text('LAN 远程服务未启动'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('remote-relay-url')));
    await tester.enterText(
      find.byKey(const ValueKey('remote-relay-url')),
      'http://relay.example:4570',
    );
    await tester.enterText(
      find.byKey(const ValueKey('remote-relay-token')),
      'secret',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('remote-apply-relay')),
    );
    await tester.tap(find.byKey(const ValueKey('remote-apply-relay')));
    await tester.pumpAndSettle();
    expect(connection.relayUrl, 'http://relay.example:4570');
    expect(connection.relayToken, 'secret');
    expect(find.textContaining('模式：自建中继'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('remote-create-pairing')),
    );
    await tester.tap(find.byKey(const ValueKey('remote-create-pairing')));
    await tester.pumpAndSettle();
    expect(find.text('用手机扫码连接'), findsOneWidget);
    expect(find.text('确认码：123456'), findsOneWidget);
    expect(find.byKey(const ValueKey('remote-qr')), findsOneWidget);
    expect(find.textContaining('?pair=pair-1#key='), findsOneWidget);
    expect(connection.pairing, isNotNull);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('remote-cancel-pairing')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('remote-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('remote-cancel-pairing')));
    await tester.pumpAndSettle();
    expect(connection.pairing, isNull);
    expect(find.text('已取消配对'), findsOneWidget);
    expect(find.byKey(const ValueKey('remote-qr')), findsNothing);
    expect(find.byKey(const ValueKey('remote-create-pairing')), findsOneWidget);

    // SSH 远程主机管理。
    Future<void> scrollRemote(String key) async {
      final finder = find.byKey(ValueKey(key));
      if (finder.evaluate().isNotEmpty) {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        return;
      }
      await tester.scrollUntilVisible(
        finder,
        250,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('remote-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
    }

    await scrollRemote('ssh-target-name');
    await tester.enterText(
      find.byKey(const ValueKey('ssh-target-name')),
      '开发机',
    );
    await scrollRemote('ssh-target-host');
    await tester.enterText(
      find.byKey(const ValueKey('ssh-target-host')),
      'dev.example.com',
    );
    await scrollRemote('ssh-target-user');
    await tester.enterText(
      find.byKey(const ValueKey('ssh-target-user')),
      'cals',
    );
    await scrollRemote('ssh-target-create');
    await tester.tap(find.byKey(const ValueKey('ssh-target-create')));
    await tester.pumpAndSettle();
    expect(connection.targets.single.name, '开发机');
    expect(connection.targets.single.user, 'cals');

    await scrollRemote('ssh-target-ssh-1');
    expect(find.textContaining('cals@dev.example.com'), findsOneWidget);

    await scrollRemote('ssh-target-test-ssh-1');
    await tester.tap(find.byKey(const ValueKey('ssh-target-test-ssh-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('SSH 测试成功'), findsOneWidget);

    await scrollRemote('ssh-target-tunnel-ssh-1');
    await tester.tap(find.byKey(const ValueKey('ssh-target-tunnel-ssh-1')));
    await tester.pumpAndSettle();
    expect(connection.targets.single.tunnelRunning, isTrue);
    expect(find.text('隧道已开启'), findsOneWidget);

    await scrollRemote('ssh-target-tunnel-ssh-1');
    await tester.tap(find.byKey(const ValueKey('ssh-target-tunnel-ssh-1')));
    await tester.pumpAndSettle();
    expect(connection.targets.single.tunnelRunning, isFalse);

    await scrollRemote('ssh-target-deploy-ssh-1');
    await tester.tap(find.byKey(const ValueKey('ssh-target-deploy-ssh-1')));
    await tester.pumpAndSettle();
    expect(connection.targets.single.tunnelRunning, isTrue);
    expect(find.textContaining('部署成功并已开启隧道'), findsOneWidget);

    await scrollRemote('ssh-target-delete-ssh-1');
    await tester.tap(find.byKey(const ValueKey('ssh-target-delete-ssh-1')));
    await tester.pumpAndSettle();
    expect(connection.targets, isEmpty);
  });
}
