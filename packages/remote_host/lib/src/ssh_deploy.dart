import 'dart:io';

/// SSH 连接目标。
class SshTarget {
  const SshTarget({required this.host, this.user, this.port});

  final String host;
  final String? user;
  final int? port;

  String get destination => user == null ? host : '$user@$host';
}

/// 构造 SSH 本地端口转发参数，把远端 daemon 端口映射到本机。
///
/// 典型用法：远端运行 `athena_daemon serve --host 127.0.0.1 --port 4567`，
/// 本机执行 `ssh -N -L 4567:127.0.0.1:4567 user@host` 后即可访问。
List<String> buildSshTunnelArgs({
  required SshTarget target,
  required int localPort,
  required int remotePort,
  bool exitOnForwardFailure = true,
}) => [
  '-N',
  if (exitOnForwardFailure) ...['-o', 'ExitOnForwardFailure=yes'],
  if (target.port != null) ...['-p', '${target.port}'],
  '-L',
  '$localPort:127.0.0.1:$remotePort',
  target.destination,
];

/// 启动 SSH 本地端口转发进程；返回的进程由调用方负责终止。
Future<Process> startSshTunnel({
  required SshTarget target,
  required int localPort,
  required int remotePort,
  String executable = 'ssh',
}) => Process.start(
  executable,
  buildSshTunnelArgs(
    target: target,
    localPort: localPort,
    remotePort: remotePort,
  ),
);
