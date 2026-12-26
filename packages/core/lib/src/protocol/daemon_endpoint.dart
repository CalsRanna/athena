/// 本地 daemon 的发现信息（写入 `~/.athena/daemon.json`，供桌面端连接）。
library;

import 'json.dart';

class DaemonEndpoint {
  const DaemonEndpoint({
    required this.host,
    required this.port,
    required this.token,
    required this.pid,
  });

  factory DaemonEndpoint.fromJson(JsonMap json) => DaemonEndpoint(
    host: jsonString(json, 'host'),
    port: jsonInt(json, 'port'),
    token: jsonString(json, 'token'),
    pid: jsonInt(json, 'pid'),
  );

  final String host;
  final int port;
  final String token;
  final int pid;

  /// WebSocket 地址（固定路径 `/ws`）。
  Uri get wsUri => Uri(scheme: 'ws', host: host, port: port, path: '/ws');

  JsonMap toJson() => {'host': host, 'port': port, 'token': token, 'pid': pid};
}
