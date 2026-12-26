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
