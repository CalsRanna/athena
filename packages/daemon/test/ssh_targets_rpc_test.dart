import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';
import 'package:athena_daemon/athena_daemon.dart';
import 'package:athena_remote_host/athena_remote_host.dart';
import 'package:test/test.dart';

class _FakeHandle implements TunnelHandle {
  bool running = true;

  @override
  bool get isRunning => running;

  @override
  void kill() => running = false;
}

void main() {
  test('manages SSH targets and tunnels over RPC', () async {
    final temp = await Directory.systemTemp.createTemp('athena-ssh-rpc-');
    addTearDown(() => temp.delete(recursive: true));
    final spawned = <List<String>>[];
    final targets = SshTargetManager(
      storePath: '${temp.path}/ssh_targets.json',
      run: (executable, args) async => ProcessResult(
        0,
        0,
        args.last.contains('athena_daemon.dart')
            ? 'athena-deployed\n'
            : 'athena-ok\n',
        '',
      ),
      spawnTunnel: (args) async {
        spawned.add(args);
        return _FakeHandle();
      },
    );
    final daemon = await DaemonServer.start(
      token: 'ssh-token',
      sshTargets: targets,
      routineStorePath: '${temp.path}/routines.json',
      workflowStorePath: '${temp.path}/workflows.json',
      artifactStorePath: '${temp.path}/artifacts.json',
      artifactExportDir: '${temp.path}/exports',
      artifactPublishedDir: '${temp.path}/published',
      extensionsDir: '${temp.path}/extensions',
    );
    addTearDown(daemon.close);
    final socket = await WebSocket.connect(
      daemon.wsUri.toString(),
      headers: {'Authorization': 'Bearer ${daemon.token}'},
    );
    addTearDown(socket.close);
    var nextId = 0;
    final pending = <int, Completer<Object?>>{};
    socket.listen((data) {
      final message = FromPortMessage.decode(jsonDecode(data! as String));
      switch (message) {
        case PortResponse(:final id, :final result):
          pending.remove(id)?.complete(result);
        case PortErrorResponse(:final id, :final error):
          pending.remove(id)?.completeError(error);
        case PortEvent():
          break;
      }
    });
    Future<Object?> request(String method, Object? params) {
      final id = ++nextId;
      final completer = Completer<Object?>();
      pending[id] = completer;
      socket.add(
        jsonEncode(
          PortRequest(id: id, method: method, params: params).toJson(),
        ),
      );
      return completer.future.timeout(const Duration(seconds: 3));
    }

    final createdRaw = await request(
      HostMethods.sshTargetsCreate,
      const SshTargetCreateParams(
        name: '开发机',
        host: 'dev.example.com',
        user: 'cals',
        localPort: 4600,
        remotePort: 4567,
      ).toJson(),
    );
    final created = SshTargetInfo.fromJson(
      jsonValueMap(createdRaw, r'$.sshTargetsCreate'),
    );
    expect(created.id, startsWith('ssh-'));

    final testRaw = await request(
      HostMethods.sshTargetsTest,
      SshTargetIdParams(id: created.id).toJson(),
    );
    expect(SshTestResult.fromJson(jsonValueMap(testRaw, r'$')).ok, isTrue);

    final deployRaw = await request(
      HostMethods.sshDeploy,
      SshTargetIdParams(id: created.id).toJson(),
    );
    final deployed = SshDeployResult.fromJson(
      jsonValueMap(deployRaw, r'$.sshDeploy'),
    );
    expect(deployed.ok, isTrue);
    expect(deployed.token, hasLength(32));

    final openRaw = await request(
      HostMethods.sshTunnelOpen,
      SshTargetIdParams(id: created.id).toJson(),
    );
    expect(
      SshTunnelResult.fromJson(jsonValueMap(openRaw, r'$')).running,
      isTrue,
    );
    expect(spawned.single, contains('4600:127.0.0.1:4567'));

    final listRaw = await request(HostMethods.sshTargetsList, const {});
    final listed = SshTargetInfo.fromJson(
      jsonValueMap(jsonValueList(listRaw, r'$').single, r'$[]'),
    );
    expect(listed.tunnelRunning, isTrue);

    await request(
      HostMethods.sshTunnelClose,
      SshTargetIdParams(id: created.id).toJson(),
    );
    await request(
      HostMethods.sshTargetsDelete,
      SshTargetIdParams(id: created.id).toJson(),
    );
    final afterRaw = await request(HostMethods.sshTargetsList, const {});
    expect(jsonValueList(afterRaw, r'$'), isEmpty);
  });
}
