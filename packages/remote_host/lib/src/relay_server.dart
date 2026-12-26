import 'dart:async';
import 'dart:io';

import 'web_app_assets.dart';
import 'web_client_html.dart';

class _RelayChannel {
  WebSocket? host;
  final Set<WebSocket> clients = {};

  bool get isEmpty => host == null && clients.isEmpty;
}

/// 自建 relay：转发主机与手机端之间的加密帧，不接触明文密钥。
///
/// `GET /client` 提供远程审批 Web 客户端；`/relay` 为 WebSocket 转发入口：
/// 主机以 `role=host&token=<token>` 注册频道，客户端以 `role=client&channel=<id>` 接入。
class RelayServer {
  RelayServer({this.host = '0.0.0.0', this.port = 0, this.token = ''});

  final String host;
  final int port;
  final String token;
  final Map<String, _RelayChannel> _channels = {};
  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;

  bool get running => _server != null;

  int? get boundPort => _server?.port;

  Future<void> start() async {
    if (_server != null) return;
    final address = host == '0.0.0.0' || host.isEmpty
        ? InternetAddress.anyIPv4
        : InternetAddress(host);
    final server = await HttpServer.bind(address, port);
    _server = server;
    _subscription = server.listen(
      (request) => unawaited(_handleHttp(request)),
      onError: (_) {},
    );
  }

  Future<void> close() async {
    for (final channel in _channels.values) {
      await channel.host?.close();
      for (final client in channel.clients.toList(growable: false)) {
        await client.close();
      }
    }
    _channels.clear();
    await _subscription?.cancel();
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _handleHttp(HttpRequest request) async {
    try {
      if (request.uri.path == '/client' ||
          request.uri.path == '/' ||
          request.uri.path == '/index.html') {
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
      if (request.uri.path == '/relay' &&
          WebSocketTransformer.isUpgradeRequest(request)) {
        final query = request.uri.queryParameters;
        final channelId = query['channel'] ?? '';
        final role = query['role'] ?? '';
        if (channelId.isEmpty || (role != 'host' && role != 'client')) {
          request.response.statusCode = HttpStatus.badRequest;
          await request.response.close();
          return;
        }
        if (role == 'host' && token.isNotEmpty && query['token'] != token) {
          request.response.statusCode = HttpStatus.forbidden;
          await request.response.close();
          return;
        }
        final socket = await WebSocketTransformer.upgrade(request);
        if (role == 'host') {
          _registerHost(channelId, socket);
        } else {
          _registerClient(channelId, socket);
        }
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

  void _registerHost(String channelId, WebSocket socket) {
    final channel = _channels.putIfAbsent(channelId, _RelayChannel.new);
    final previous = channel.host;
    if (previous != null && previous != socket) {
      unawaited(previous.close());
    }
    channel.host = socket;
    socket.listen(
      (Object? data) {
        for (final client in channel.clients.toList(growable: false)) {
          _forward(client, data);
        }
      },
      onDone: () {
        if (channel.host == socket) channel.host = null;
        for (final client in channel.clients.toList(growable: false)) {
          unawaited(client.close());
        }
        channel.clients.clear();
        _cleanup(channelId);
      },
      onError: (Object _) {
        if (channel.host == socket) channel.host = null;
        _cleanup(channelId);
      },
      cancelOnError: true,
    );
  }

  void _registerClient(String channelId, WebSocket socket) {
    final channel = _channels.putIfAbsent(channelId, _RelayChannel.new);
    channel.clients.add(socket);
    socket.listen(
      (Object? data) {
        final host = channel.host;
        if (host != null) _forward(host, data);
      },
      onDone: () {
        channel.clients.remove(socket);
        if (channel.clients.isEmpty) {
          final host = channel.host;
          channel.host = null;
          if (host != null) unawaited(host.close());
        }
        _cleanup(channelId);
      },
      onError: (Object _) {
        channel.clients.remove(socket);
        _cleanup(channelId);
      },
      cancelOnError: true,
    );
  }

  void _forward(WebSocket target, Object? data) {
    if (target.readyState != WebSocket.open) return;
    try {
      target.add(data);
    } on Object {
      // 对端已断开。
    }
  }

  void _cleanup(String channelId) {
    final channel = _channels[channelId];
    if (channel != null && channel.isEmpty) _channels.remove(channelId);
  }
}
