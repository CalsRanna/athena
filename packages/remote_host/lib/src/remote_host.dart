import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:athena_core/athena_core.dart';

import 'remote_cipher.dart';
import 'web_app_assets.dart';
import 'web_client_html.dart';

/// 远程请求处理回调（由 daemon 提供白名单方法）。
typedef RemoteRpcHandler = Future<Object?> Function(
  String method,
  JsonMap params,
);

/// 自建 relay 配置：配对流量经 relay 服务器在主机与手机之间转发。
class RemoteRelayConfig {
  const RemoteRelayConfig({
    required this.clientBaseUrl,
    required this.wsUrl,
    this.token = '',
  });

  /// 由 relay 基础地址（`http://host:port`）构造配置。
  factory RemoteRelayConfig.fromUrl(String baseUrl, {String token = ''}) {
    final trimmed = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final uri = Uri.parse(trimmed);
    final wsScheme = uri.scheme == 'https' ? 'wss' : 'ws';
    final basePath = uri.path.isEmpty ? '' : uri.path;
    return RemoteRelayConfig(
      clientBaseUrl: uri.replace(path: '$basePath/client').toString(),
      wsUrl: uri.replace(scheme: wsScheme, path: '$basePath/relay').toString(),
      token: token,
    );
  }

  /// Web 客户端页面地址（例如 `http://relay:4570/client`）。
  final String clientBaseUrl;

  /// 主机接入的 WebSocket 地址（例如 `ws://relay:4570/relay`）。
  final String wsUrl;
  final String token;
}

/// 一次配对的数据（[secret] 编入二维码 URL 的片段中）。
class RemotePairingData {
  const RemotePairingData({
    required this.id,
    required this.code,
    required this.secret,
    required this.url,
    required this.expiresAt,
  });

  final String id;
  final String code;
  final String secret;
  final String url;
  final int expiresAt;

  RemotePairingOffer toOffer() =>
      RemotePairingOffer(id: id, code: code, url: url, expiresAt: expiresAt);
}

class _PendingPairing {
  _PendingPairing(this.data);

  RemotePairingData data;
  RemoteCipher? cipher;
  String? serverNonce;
  WebSocket? relaySocket;
}

class _RemoteClient {
  _RemoteClient(this.socket);

  final WebSocket socket;
  RemoteCipher? cipher;
  _PendingPairing? pending;
  bool authenticated = false;
  int clientSeq = 0;
  int serverSeq = 0;
}

/// RemoteHost：LAN 远程通道，提供配对二维码、加密握手与 Web 审批客户端。
class RemoteHost {
  RemoteHost({
    required this.rpc,
    this.bindAddress = '0.0.0.0',
    this.port = 0,
    int Function()? now,
    this.pairingTtl = const Duration(minutes: 5),
    this.relay,
  }) : _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final RemoteRpcHandler rpc;
  final String bindAddress;
  final int port;
  final Duration pairingTtl;

  /// 配置后配对与远程连接经自建 relay 转发，不再直接暴露本机端口。
  final RemoteRelayConfig? relay;
  final int Function() _now;
  final Map<String, _PendingPairing> _pairings = {};
  final Set<_RemoteClient> _clients = {};
  final Random _random = Random.secure();
  HttpServer? _server;
  StreamSubscription<HttpRequest>? _httpSubscription;
  String? _displayHost;

  bool get running => _server != null || relay != null;

  int? get boundPort => _server?.port;

  String? get baseUrl => _server != null
      ? 'http://$_displayHost:${_server!.port}'
      : relay?.clientBaseUrl;

  int get pairedConnections =>
      _clients.where((client) => client.authenticated).length;

  RemotePairingData? get currentPairing {
    _prune();
    if (_pairings.isEmpty) return null;
    return _pairings.values.last.data;
  }

  Future<void> start() async {
    if (_server != null) return;
    _displayHost = await _resolveDisplayHost();
    final address = bindAddress.isEmpty || bindAddress == '0.0.0.0'
        ? InternetAddress.anyIPv4
        : InternetAddress(bindAddress);
    final server = await HttpServer.bind(address, port);
    _server = server;
    _httpSubscription = server.listen(
      (request) => unawaited(_handleHttp(request)),
      onError: (_) {},
    );
  }

  Future<String> _resolveDisplayHost() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          if (!address.isLoopback) return address.address;
        }
      }
    } on Object {
      // 无法枚举网卡时退回回环地址。
    }
    return '127.0.0.1';
  }

  Future<RemotePairingData> createPairing() async {
    final relayConfig = relay;
    if (relayConfig == null && _server == null) await start();
    _prune();
    final id = _randomHex(8);
    final secret = _randomHex(32);
    final code = (_random.nextInt(1000000)).toString().padLeft(6, '0');
    final now = _now();
    final expiresAt = now + pairingTtl.inMilliseconds;
    final pending = _PendingPairing(
      RemotePairingData(
        id: id,
        code: code,
        secret: secret,
        url: '',
        expiresAt: expiresAt,
      ),
    );
    final String url;
    if (relayConfig == null) {
      url = '$baseUrl/?pair=$id#key=$secret';
      _pairings[id] = _PendingPairing(
        RemotePairingData(
          id: id,
          code: code,
          secret: secret,
          url: url,
          expiresAt: expiresAt,
        ),
      );
    } else {
      final channel = _randomHex(8);
      final wsUri = Uri.parse(relayConfig.wsUrl).replace(
        queryParameters: {
          'channel': channel,
          'role': 'host',
          if (relayConfig.token.isNotEmpty) 'token': relayConfig.token,
        },
      );
      final socket = await WebSocket.connect(wsUri.toString());
      final data = RemotePairingData(
        id: id,
        code: code,
        secret: secret,
        url:
            '${relayConfig.clientBaseUrl}?channel=$channel&pair=$id'
            '#key=$secret',
        expiresAt: expiresAt,
      );
      pending
        ..data = data
        ..relaySocket = socket;
      url = data.url;
      _pairings[id] = pending;
      _handleSocket(socket);
    }
    final stored = _pairings[id]!.data;
    return stored;
  }

  void cancelPairing() {
    for (final pending in _pairings.values) {
      final socket = pending.relaySocket;
      if (socket != null) {
        unawaited(socket.close());
      }
    }
    _pairings.clear();
  }

  /// 向所有已认证的远程客户端广播事件（明文 JSON，按通道加密）。
  void publishEvent(JsonMap event) {
    if (_clients.isEmpty) return;
    for (final client in _clients.toList(growable: false)) {
      if (!client.authenticated) continue;
      unawaited(_sendEncrypted(client, {'type': 'event', 'event': event}));
    }
  }

  Future<void> close() async {
    _pairings.clear();
    for (final client in _clients.toList(growable: false)) {
      await client.socket.close();
    }
    _clients.clear();
    await _httpSubscription?.cancel();
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _handleHttp(HttpRequest request) async {
    try {
      if (request.uri.path == '/' ||
          request.uri.path == '/index.html' ||
          request.uri.path == '/client') {
        request.response.headers.contentType = ContentType(
          'text',
          'html',
          charset: 'utf-8',
        );
        request.response.write(remoteWebClientHtml);
        await request.response.close();
        return;
      }
      final asset = remoteWebAssetForPath(request.uri.path);
      if (asset != null) {
        request.response.headers.set(
          HttpHeaders.contentTypeHeader,
          asset.contentType,
        );
        request.response.write(asset.body);
        await request.response.close();
        return;
      }
      if (request.uri.path == '/remote' &&
          WebSocketTransformer.isUpgradeRequest(request)) {
        final socket = await WebSocketTransformer.upgrade(request);
        _handleSocket(socket);
        return;
      }
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    } on Object {
      try {
        await request.response.close();
      } on Object {
        // 连接已断开。
      }
    }
  }

  void _handleSocket(WebSocket socket) {
    final client = _RemoteClient(socket);
    _clients.add(client);
    socket.listen(
      (Object? data) {
        if (data is! String) return;
        unawaited(_onMessage(client, data));
      },
      onDone: () => _clients.remove(client),
      onError: (Object _) => _clients.remove(client),
      cancelOnError: true,
    );
  }

  Future<void> _onMessage(_RemoteClient client, String raw) async {
    if (!client.authenticated) {
      if (client.cipher == null) {
        final Map<String, Object?> message;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is! Map) throw const FormatException('not map');
          message = decoded.cast<String, Object?>();
        } on Object {
          await _sendPlain(client, {'type': 'error', 'message': '消息格式错误'});
          return;
        }
        if (message['type'] != 'hello') {
          await _sendPlain(client, {'type': 'error', 'message': '需要先握手'});
          return;
        }
        final pairingId = message['pairingId'];
        final clientNonce = message['clientNonce'];
        if (pairingId is! String || clientNonce is! String) {
          await _sendPlain(client, {'type': 'error', 'message': '缺少握手参数'});
          return;
        }
        _prune();
        final pending = _pairings[pairingId];
        if (pending == null) {
          await _sendPlain(client, {'type': 'error', 'message': '配对已失效，请重新扫码'});
          await client.socket.close();
          return;
        }
        final serverNonce = _randomHex(16);
        final cipher = RemoteCipher(
          secret: utf8.encode(pending.data.secret),
          clientNonce: clientNonce,
          serverNonce: serverNonce,
        );
        pending
          ..cipher = cipher
          ..serverNonce = serverNonce;
        client
          ..cipher = cipher
          ..pending = pending;
        await _sendPlain(client, {
          'type': 'challenge',
          'serverNonce': serverNonce,
        });
        return;
      }
      final String plain;
      try {
        plain = client.cipher!.decrypt(raw, expectedSeq: 0);
      } on RemoteCipherException {
        await _sendPlain(client, {'type': 'error', 'message': '配对验证失败'});
        await client.socket.close();
        return;
      }
      final Map<String, Object?> message;
      try {
        final decoded = jsonDecode(plain);
        if (decoded is! Map) throw const FormatException('not map');
        message = decoded.cast<String, Object?>();
      } on Object {
        await client.socket.close();
        return;
      }
      if (message['type'] != 'auth') {
        await client.socket.close();
        return;
      }
      client.clientSeq = 1;
      _pairings.remove(client.pending?.data.id);
      client
        ..authenticated = true
        ..pending = null;
      await _sendEncrypted(client, {'type': 'ready'});
      return;
    }
    final String plain;
    try {
      plain = client.cipher!.decrypt(raw, expectedSeq: client.clientSeq);
    } on RemoteCipherException {
      await client.socket.close();
      return;
    }
    client.clientSeq++;
    final Map<String, Object?> message;
    try {
      final decoded = jsonDecode(plain);
      if (decoded is! Map) throw const FormatException('not map');
      message = decoded.cast<String, Object?>();
    } on Object {
      return;
    }
    if (message['type'] != 'request') return;
    final id = message['id'];
    final method = message['method'];
    if (method is! String) return;
    final rawParams = message['params'];
    final params = rawParams is Map
        ? rawParams.cast<String, Object?>()
        : const <String, Object?>{};
    try {
      final result = await rpc(method, params);
      await _sendEncrypted(client, {
        'type': 'response',
        'id': id,
        'result': result,
      });
    } on Object catch (error) {
      await _sendEncrypted(client, {
        'type': 'error',
        'id': id,
        'message': formatPortErrorMessage(error),
      });
    }
  }

  Future<void> _sendPlain(
    _RemoteClient client,
    Map<String, Object?> payload,
  ) async {
    if (client.socket.readyState != WebSocket.open) return;
    try {
      client.socket.add(jsonEncode(payload));
    } on Object {
      // 连接已断开。
    }
  }

  Future<void> _sendEncrypted(
    _RemoteClient client,
    Map<String, Object?> payload,
  ) async {
    final cipher = client.cipher;
    if (cipher == null) return;
    if (client.socket.readyState != WebSocket.open) return;
    try {
      client.socket.add(
        cipher.encrypt(jsonEncode(payload), seq: client.serverSeq),
      );
      client.serverSeq++;
    } on Object {
      // 连接已断开。
    }
  }

  void _prune() {
    final now = _now();
    _pairings.removeWhere((_, pending) => pending.data.expiresAt <= now);
  }

  String _randomHex(int bytes) {
    final buffer = StringBuffer();
    for (var index = 0; index < bytes; index++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
