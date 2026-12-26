import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

/// 桌面端与 daemon 的连接抽象，便于测试时替换。
abstract class DaemonConnection {
  /// daemon 推送的事件。
  Stream<HostEvent> get events;

  /// 连接断开通知。
  Stream<void> get onClosed;

  bool get isConnected;

  Future<void> connect(DaemonEndpoint endpoint);

  Future<Object?> request(String method, Object? params);

  Future<void> close();
}

/// 经由 WebSocket 连接本地 daemon 的客户端。
class DaemonClient implements DaemonConnection {
  WebSocket? _socket;
  int _nextId = 0;
  final Map<int, Completer<Object?>> _pending = {};
  final StreamController<HostEvent> _events =
      StreamController<HostEvent>.broadcast();
  final StreamController<void> _closed = StreamController<void>.broadcast();

  @override
  Stream<HostEvent> get events => _events.stream;

  @override
  Stream<void> get onClosed => _closed.stream;

  @override
  bool get isConnected =>
      _socket != null && _socket!.readyState == WebSocket.open;

  @override
  Future<void> connect(DaemonEndpoint endpoint) async {
    await close();
    final socket = await WebSocket.connect(
      endpoint.wsUri.toString(),
      headers: {HttpHeaders.authorizationHeader: 'Bearer ${endpoint.token}'},
    );
    _socket = socket;
    socket.listen(
      _handleMessage,
      onDone: _handleClosed,
      onError: (Object _) => _handleClosed(),
      cancelOnError: true,
    );
  }

  @override
  Future<Object?> request(String method, Object? params) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) {
      return Future<Object?>.error(
        PortRequestError(
          code: PortErrorCode.unavailable.wireName,
          message: 'Daemon is not connected',
        ),
      );
    }
    final id = ++_nextId;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    socket.add(
      jsonEncode(PortRequest(id: id, method: method, params: params).toJson()),
    );
    return completer.future;
  }

  void _handleMessage(Object? data) {
    if (data is! String) return;
    final FromPortMessage message;
    try {
      message = FromPortMessage.decode(jsonDecode(data));
    } on Object {
      return;
    }
    switch (message) {
      case PortResponse(:final id, :final result):
        _pending.remove(id)?.complete(result);
      case PortErrorResponse(:final id, :final error):
        _pending
            .remove(id)
            ?.completeError(PortRequestError.fromPortError(error));
      case PortEvent(:final event):
        if (event is Map) {
          try {
            _events.add(HostEvent.fromJson(jsonValueMap(event, r'$.event')));
          } on Object {
            // 无法解码的事件直接忽略，不让单条事件打断连接。
          }
        }
    }
  }

  void _handleClosed() {
    if (_socket == null) return;
    _socket = null;
    final pending = _pending.values.toList(growable: false);
    _pending.clear();
    for (final completer in pending) {
      if (!completer.isCompleted) {
        completer.completeError(
          PortRequestError(
            code: PortErrorCode.unavailable.wireName,
            message: 'Daemon connection closed',
          ),
        );
      }
    }
    if (!_closed.isClosed) _closed.add(null);
  }

  @override
  Future<void> close() async {
    final socket = _socket;
    if (socket == null) return;
    _socket = null;
    try {
      await socket.close();
    } on Object {
      // 已关闭。
    }
    _handleClosed();
  }
}
