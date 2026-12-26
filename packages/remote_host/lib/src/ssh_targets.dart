import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:athena_core/athena_core.dart';

import 'ssh_deploy.dart';

String _defaultAthenaHome() {
  final override = Platform.environment['ATHENA_HOME'];
  if (override != null && override.trim().isNotEmpty) return override;
  final home =
      Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'] ??
      Directory.current.path;
  return '$home${Platform.pathSeparator}.athena';
}

Future<ProcessResult> _defaultRun(String executable, List<String> args) =>
    Process.run(executable, args);

/// 正在运行的 SSH 隧道句柄。
abstract class TunnelHandle {
  bool get isRunning;

  void kill();
}

class _ProcessTunnelHandle implements TunnelHandle {
  _ProcessTunnelHandle(this._process) {
    _process.exitCode.then((_) => _running = false);
  }

  final Process _process;
  bool _running = true;

  @override
  bool get isRunning => _running;

  @override
  void kill() {
    if (!_running) return;
    _running = false;
    _process.kill();
  }
}

class _StoredTarget {
  _StoredTarget({
    required this.id,
    required this.name,
    required this.host,
    required this.user,
    required this.sshPort,
    required this.localPort,
    required this.remotePort,
    required this.createdAt,
    required this.remoteRepoPath,
  });

  factory _StoredTarget.fromJson(JsonMap json) => _StoredTarget(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    host: jsonString(json, 'host'),
    user: jsonStringOrNull(json, 'user'),
    sshPort: jsonIntOrNull(json, 'sshPort'),
    localPort: jsonInt(json, 'localPort'),
    remotePort: jsonInt(json, 'remotePort'),
    createdAt: jsonIntOrNull(json, 'createdAt') ?? 0,
    remoteRepoPath: jsonStringOrNull(json, 'remoteRepoPath'),
  );

  final String id;
  final String name;
  final String host;
  final String? user;
  final int? sshPort;
  final int localPort;
  final int remotePort;
  final int createdAt;
  final String? remoteRepoPath;

  SshTarget get sshTarget => SshTarget(host: host, user: user, port: sshPort);

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'host': host,
    ...withOptional({}, 'user', user),
    ...withOptional({}, 'sshPort', sshPort),
    'localPort': localPort,
    'remotePort': remotePort,
    'createdAt': createdAt,
    ...withOptional({}, 'remoteRepoPath', remoteRepoPath),
  };
}

/// SSH 远程主机目标存储与隧道管理。
///
/// 目标持久化在 JSON 文件中；隧道是受管的本机 `ssh -N -L` 子进程。
class SshTargetManager {
  SshTargetManager({
    String? storePath,
    Future<ProcessResult> Function(String executable, List<String> args)? run,
    Future<TunnelHandle> Function(List<String> args)? spawnTunnel,
    int Function()? now,
  }) : storePath =
           storePath ??
           '${_defaultAthenaHome()}${Platform.pathSeparator}ssh_targets.json',
       _run = run ?? _defaultRun,
       _spawn = spawnTunnel ?? _defaultSpawn,
       _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final String storePath;
  final Future<ProcessResult> Function(String executable, List<String> args)
  _run;
  final Future<TunnelHandle> Function(List<String> args) _spawn;
  final int Function() _now;
  final Map<String, _StoredTarget> _targets = {};
  final Map<String, TunnelHandle> _tunnels = {};
  final Random _random = Random.secure();
  int _sequence = 0;

  static Future<TunnelHandle> _defaultSpawn(List<String> args) async =>
      _ProcessTunnelHandle(await Process.start('ssh', args));

  List<SshTargetInfo> list() {
    final items = _targets.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return [
      for (final target in items)
        SshTargetInfo(
          id: target.id,
          name: target.name,
          host: target.host,
          user: target.user,
          sshPort: target.sshPort,
          localPort: target.localPort,
          remotePort: target.remotePort,
          tunnelRunning: isTunnelRunning(target.id),
          createdAt: target.createdAt,
          remoteRepoPath: target.remoteRepoPath,
        ),
    ];
  }

  Future<void> load() async {
    _targets.clear();
    final file = File(storePath);
    if (!await file.exists()) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      final map = jsonValueMap(decoded, 'ssh_targets.json');
      for (final item in jsonListOrNull(map, 'targets') ?? const []) {
        final target = _StoredTarget.fromJson(
          jsonValueMap(item, r'$.targets[]'),
        );
        _targets[target.id] = target;
      }
    } on Object {
      // 文件损坏时按空列表处理。
    }
  }

  Future<SshTargetInfo> create(SshTargetCreateParams params) async {
    final name = params.name.trim();
    final host = params.host.trim();
    if (name.isEmpty || host.isEmpty) {
      throw const FormatException('远程主机需要名称与主机地址');
    }
    if (params.localPort < 1 || params.localPort > 65535) {
      throw const FormatException('本地端口需要在 1–65535 之间');
    }
    if (params.remotePort < 1 || params.remotePort > 65535) {
      throw const FormatException('远端端口需要在 1–65535 之间');
    }
    final sshPort = params.sshPort;
    if (sshPort != null && (sshPort < 1 || sshPort > 65535)) {
      throw const FormatException('SSH 端口需要在 1–65535 之间');
    }
    final now = _now();
    final id = 'ssh-${now.toRadixString(36)}-${++_sequence}';
    final target = _StoredTarget(
      id: id,
      name: name,
      host: host,
      user: params.user?.trim().isEmpty ?? true ? null : params.user!.trim(),
      sshPort: sshPort,
      localPort: params.localPort,
      remotePort: params.remotePort,
      createdAt: now,
      remoteRepoPath: params.remoteRepoPath?.trim().isEmpty ?? true
          ? null
          : params.remoteRepoPath!.trim(),
    );
    _targets[id] = target;
    await _persist();
    return list().firstWhere((item) => item.id == id);
  }

  Future<void> delete(String id) async {
    _require(id);
    _tunnels.remove(id)?.kill();
    _targets.remove(id);
    await _persist();
  }

  /// 用 `ssh -o BatchMode=yes` 执行一次远端探测命令。
  Future<SshTestResult> test(String id) async {
    final target = _require(id);
    final args = [
      '-o',
      'BatchMode=yes',
      '-o',
      'ConnectTimeout=5',
      if (target.sshPort != null) ...['-p', '${target.sshPort}'],
      target.sshTarget.destination,
      'echo athena-ok',
    ];
    try {
      final result = await _run('ssh', args);
      final output = '${result.stdout}${result.stderr}'.trim();
      final ok = result.exitCode == 0 && output.contains('athena-ok');
      return SshTestResult(
        ok: ok,
        output: output.isEmpty
            ? (result.exitCode == 0 ? 'ok' : 'ssh 退出码 ${result.exitCode}')
            : output,
      );
    } on Object catch (error) {
      return SshTestResult(ok: false, output: '$error');
    }
  }

  /// 通过 SSH 在远端仓库启动 daemon（nohup 后台运行），返回随机访问 token。
  Future<SshDeployResult> deploy(String id) async {
    final target = _require(id);
    final token = _randomHex(16);
    final repoPath = target.remoteRepoPath ?? '~/.athena/athena';
    final command =
        'cd ${_shellQuote(repoPath)} && mkdir -p ~/.athena && '
        'nohup dart run packages/daemon/bin/athena_daemon.dart serve '
        '--host 127.0.0.1 --port ${target.remotePort} --token $token '
        '</dev/null > ~/.athena/athena-daemon.log 2>&1 & echo athena-deployed';
    final args = [
      '-o',
      'BatchMode=yes',
      '-o',
      'ConnectTimeout=10',
      if (target.sshPort != null) ...['-p', '${target.sshPort}'],
      target.sshTarget.destination,
      command,
    ];
    try {
      final result = await _run('ssh', args);
      final output = '${result.stdout}${result.stderr}'.trim();
      final ok = result.exitCode == 0 && output.contains('athena-deployed');
      return SshDeployResult(ok: ok, output: output, token: token);
    } on Object catch (error) {
      return SshDeployResult(ok: false, output: '$error', token: token);
    }
  }

  Future<SshTunnelResult> openTunnel(String id) async {
    final target = _require(id);
    final existing = _tunnels[target.id];
    if (existing == null || !existing.isRunning) {
      final args = buildSshTunnelArgs(
        target: target.sshTarget,
        localPort: target.localPort,
        remotePort: target.remotePort,
      );
      _tunnels[target.id] = await _spawn(args);
    }
    return SshTunnelResult(
      running: true,
      localPort: target.localPort,
      remotePort: target.remotePort,
    );
  }

  Future<SshTunnelResult> closeTunnel(String id) async {
    final target = _require(id);
    _tunnels.remove(id)?.kill();
    return SshTunnelResult(
      running: false,
      localPort: target.localPort,
      remotePort: target.remotePort,
    );
  }

  bool isTunnelRunning(String id) {
    final handle = _tunnels[id];
    if (handle == null) return false;
    if (!handle.isRunning) {
      _tunnels.remove(id);
      return false;
    }
    return true;
  }

  void closeAll() {
    for (final handle in _tunnels.values) {
      handle.kill();
    }
    _tunnels.clear();
  }

  _StoredTarget _require(String id) {
    final target = _targets[id];
    if (target == null) {
      throw FormatException('远程主机不存在：$id');
    }
    return target;
  }

  String _randomHex(int bytes) {
    final buffer = StringBuffer();
    for (var index = 0; index < bytes; index++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  String _shellQuote(String value) => "'${value.replaceAll("'", "'\\''")}'";

  Future<void> _persist() async {
    final file = File(storePath);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp-$pid');
    final items = _targets.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    await temporary.writeAsString(
      jsonEncode({'targets': items.map((target) => target.toJson()).toList()}),
    );
    await temporary.rename(file.path);
  }
}
