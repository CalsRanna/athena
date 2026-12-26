import 'dart:io';

import 'package:athena_core/athena_core.dart';
import 'package:athena_remote_host/athena_remote_host.dart';
import 'package:test/test.dart';

class _FakeHandle implements TunnelHandle {
  bool running = true;
  int kills = 0;

  @override
  bool get isRunning => running;

  @override
  void kill() {
    kills++;
    running = false;
  }
}

void main() {
  late Directory tempDir;
  late SshTargetManager manager;
  late _FakeHandle handle;
  final spawned = <List<String>>[];
  final runArgs = <List<String>>[];
  var runOk = true;

  SshTargetManager createManager() => SshTargetManager(
    storePath: '${tempDir.path}/ssh_targets.json',
    run: (executable, args) async {
      runArgs.add(args);
      if (args.last.contains('athena_daemon.dart')) {
        return ProcessResult(0, 0, 'athena-deployed\n', '');
      }
      return ProcessResult(
        0,
        runOk ? 0 : 255,
        runOk ? 'athena-ok\n' : '',
        runOk ? '' : 'Permission denied',
      );
    },
    spawnTunnel: (args) async {
      spawned.add(args);
      handle = _FakeHandle();
      return handle;
    },
  );

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('athena-ssh-');
    spawned.clear();
    runArgs.clear();
    runOk = true;
    manager = createManager();
    await manager.load();
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('creates, persists and deletes SSH targets', () async {
    final target = await manager.create(
      const SshTargetCreateParams(
        name: '开发机',
        host: 'dev.example.com',
        user: 'cals',
        sshPort: 2222,
        localPort: 4600,
        remotePort: 4567,
        remoteRepoPath: '/opt/athena',
      ),
    );
    expect(target.id, startsWith('ssh-'));
    expect(target.tunnelRunning, isFalse);
    expect(target.remoteRepoPath, '/opt/athena');

    final reloaded = createManager();
    await reloaded.load();
    final list = reloaded.list();
    expect(list.single.host, 'dev.example.com');
    expect(list.single.user, 'cals');
    expect(list.single.sshPort, 2222);
    expect(list.single.localPort, 4600);
    expect(list.single.remoteRepoPath, '/opt/athena');

    await expectLater(
      manager.create(const SshTargetCreateParams(name: '', host: 'h')),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      manager.create(
        const SshTargetCreateParams(name: 'x', host: 'h', localPort: 0),
      ),
      throwsA(isA<FormatException>()),
    );
    await manager.delete(target.id);
    expect(manager.list(), isEmpty);
    await expectLater(
      manager.delete(target.id),
      throwsA(isA<FormatException>()),
    );
  });

  test('tests SSH connectivity and manages tunnel lifecycle', () async {
    final target = await manager.create(
      const SshTargetCreateParams(
        name: '开发机',
        host: 'dev.example.com',
        user: 'cals',
        localPort: 4600,
        remotePort: 4567,
        remoteRepoPath: '/opt/athena',
      ),
    );

    final ok = await manager.test(target.id);
    expect(ok.ok, isTrue);
    expect(ok.output, contains('athena-ok'));
    expect(runArgs.single, [
      '-o',
      'BatchMode=yes',
      '-o',
      'ConnectTimeout=5',
      'cals@dev.example.com',
      'echo athena-ok',
    ]);

    runOk = false;
    final failed = await manager.test(target.id);
    expect(failed.ok, isFalse);
    expect(failed.output, contains('Permission denied'));

    final deployed = await manager.deploy(target.id);
    expect(deployed.ok, isTrue);
    expect(deployed.output, contains('athena-deployed'));
    expect(deployed.token, hasLength(32));
    final deployCommand = runArgs.last.last;
    expect(deployCommand, contains("cd '/opt/athena'"));
    expect(
      deployCommand,
      contains('dart run packages/daemon/bin/athena_daemon.dart serve'),
    );
    expect(deployCommand, contains('--port 4567 --token ${deployed.token}'));

    final opened = await manager.openTunnel(target.id);
    expect(opened.running, isTrue);
    expect(opened.localPort, 4600);
    expect(spawned.single, [
      '-N',
      '-o',
      'ExitOnForwardFailure=yes',
      '-L',
      '4600:127.0.0.1:4567',
      'cals@dev.example.com',
    ]);
    expect(manager.isTunnelRunning(target.id), isTrue);
    expect(manager.list().single.tunnelRunning, isTrue);

    // 重复打开不会重复创建进程。
    await manager.openTunnel(target.id);
    expect(spawned, hasLength(1));

    final closed = await manager.closeTunnel(target.id);
    expect(closed.running, isFalse);
    expect(handle.kills, 1);
    expect(manager.isTunnelRunning(target.id), isFalse);
    expect(manager.list().single.tunnelRunning, isFalse);
  });
}
