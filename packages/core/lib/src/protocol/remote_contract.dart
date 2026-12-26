/// 远程访问契约：LAN 配对、E2EE 连接与 Web 审批客户端。
library;

import 'json.dart';

/// 一次待扫描的配对邀请（二维码内容即 [url]）。
class RemotePairingOffer {
  const RemotePairingOffer({
    required this.id,
    required this.code,
    required this.url,
    required this.expiresAt,
  });

  factory RemotePairingOffer.fromJson(JsonMap json) => RemotePairingOffer(
    id: jsonString(json, 'id'),
    code: jsonString(json, 'code'),
    url: jsonString(json, 'url'),
    expiresAt: jsonInt(json, 'expiresAt'),
  );

  final String id;

  /// 桌面上显示的 6 位确认码。
  final String code;

  /// 含配对密钥片段的页面地址，编码进二维码供手机扫码打开。
  final String url;
  final int expiresAt;

  JsonMap toJson() => {
    'id': id,
    'code': code,
    'url': url,
    'expiresAt': expiresAt,
  };
}

/// 远程访问状态。
class RemoteStatus {
  const RemoteStatus({
    required this.running,
    required this.url,
    required this.pairedConnections,
    required this.pairing,
    this.relayUrl,
  });

  factory RemoteStatus.fromJson(JsonMap json) => RemoteStatus(
    running: json['running'] == true,
    url: jsonStringOrNull(json, 'url'),
    pairedConnections: jsonIntOrNull(json, 'pairedConnections') ?? 0,
    pairing: json['pairing'] == null
        ? null
        : RemotePairingOffer.fromJson(jsonMap(json, 'pairing')),
    relayUrl: jsonStringOrNull(json, 'relayUrl'),
  );

  final bool running;
  final String? url;
  final int pairedConnections;
  final RemotePairingOffer? pairing;

  /// 配置自建 relay 时为 relay 的 Web 客户端地址。
  final String? relayUrl;

  JsonMap toJson() => {
    'running': running,
    ...withOptional({}, 'url', url),
    'pairedConnections': pairedConnections,
    ...withOptional({}, 'pairing', pairing?.toJson()),
    ...withOptional({}, 'relayUrl', relayUrl),
  };
}

/// `remote.configure` 参数：配置自建 relay；`relayUrl` 为空表示使用局域网直连。
class RemoteConfigureParams {
  const RemoteConfigureParams({this.relayUrl, this.relayToken});

  factory RemoteConfigureParams.fromJson(JsonMap json) => RemoteConfigureParams(
    relayUrl: jsonStringOrNull(json, 'relayUrl'),
    relayToken: jsonStringOrNull(json, 'relayToken'),
  );

  final String? relayUrl;
  final String? relayToken;

  JsonMap toJson() => {
    ...withOptional({}, 'relayUrl', relayUrl),
    ...withOptional({}, 'relayToken', relayToken),
  };
}

/// 一个通过 SSH 访问的远程主机目标。
class SshTargetInfo {
  const SshTargetInfo({
    required this.id,
    required this.name,
    required this.host,
    required this.user,
    required this.sshPort,
    required this.localPort,
    required this.remotePort,
    required this.tunnelRunning,
    required this.createdAt,
  });

  factory SshTargetInfo.fromJson(JsonMap json) => SshTargetInfo(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    host: jsonString(json, 'host'),
    user: jsonStringOrNull(json, 'user'),
    sshPort: jsonIntOrNull(json, 'sshPort'),
    localPort: jsonInt(json, 'localPort'),
    remotePort: jsonInt(json, 'remotePort'),
    tunnelRunning: json['tunnelRunning'] == true,
    createdAt: jsonIntOrNull(json, 'createdAt') ?? 0,
  );

  final String id;
  final String name;
  final String host;
  final String? user;
  final int? sshPort;
  final int localPort;
  final int remotePort;
  final bool tunnelRunning;
  final int createdAt;

  SshTargetInfo copyWith({bool? tunnelRunning}) => SshTargetInfo(
    id: id,
    name: name,
    host: host,
    user: user,
    sshPort: sshPort,
    localPort: localPort,
    remotePort: remotePort,
    tunnelRunning: tunnelRunning ?? this.tunnelRunning,
    createdAt: createdAt,
  );

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'host': host,
    ...withOptional({}, 'user', user),
    ...withOptional({}, 'sshPort', sshPort),
    'localPort': localPort,
    'remotePort': remotePort,
    'tunnelRunning': tunnelRunning,
    'createdAt': createdAt,
  };
}

/// `ssh.targets.create` 参数。
class SshTargetCreateParams {
  const SshTargetCreateParams({
    required this.name,
    required this.host,
    this.user,
    this.sshPort,
    this.localPort = 4567,
    this.remotePort = 4567,
  });

  factory SshTargetCreateParams.fromJson(JsonMap json) => SshTargetCreateParams(
    name: jsonString(json, 'name'),
    host: jsonString(json, 'host'),
    user: jsonStringOrNull(json, 'user'),
    sshPort: jsonIntOrNull(json, 'sshPort'),
    localPort: jsonIntOrNull(json, 'localPort') ?? 4567,
    remotePort: jsonIntOrNull(json, 'remotePort') ?? 4567,
  );

  final String name;
  final String host;
  final String? user;
  final int? sshPort;
  final int localPort;
  final int remotePort;

  JsonMap toJson() => {
    'name': name,
    'host': host,
    ...withOptional({}, 'user', user),
    ...withOptional({}, 'sshPort', sshPort),
    'localPort': localPort,
    'remotePort': remotePort,
  };
}

/// `ssh.targets.delete` / `ssh.targets.test` / `ssh.tunnel.open` / `ssh.tunnel.close` 参数。
class SshTargetIdParams {
  const SshTargetIdParams({required this.id});

  factory SshTargetIdParams.fromJson(JsonMap json) =>
      SshTargetIdParams(id: jsonString(json, 'id'));

  final String id;

  JsonMap toJson() => {'id': id};
}

/// `ssh.targets.test` 结果。
class SshTestResult {
  const SshTestResult({required this.ok, required this.output});

  factory SshTestResult.fromJson(JsonMap json) => SshTestResult(
    ok: json['ok'] == true,
    output: jsonStringOrNull(json, 'output') ?? '',
  );

  final bool ok;
  final String output;

  JsonMap toJson() => {'ok': ok, 'output': output};
}

/// `ssh.tunnel.open` / `ssh.tunnel.close` 结果。
class SshTunnelResult {
  const SshTunnelResult({
    required this.running,
    required this.localPort,
    required this.remotePort,
  });

  factory SshTunnelResult.fromJson(JsonMap json) => SshTunnelResult(
    running: json['running'] == true,
    localPort: jsonInt(json, 'localPort'),
    remotePort: jsonInt(json, 'remotePort'),
  );

  final bool running;
  final int localPort;
  final int remotePort;

  JsonMap toJson() => {
    'running': running,
    'localPort': localPort,
    'remotePort': remotePort,
  };
}
