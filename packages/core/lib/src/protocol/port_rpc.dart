/// 端口 RPC 信封（移植自 `src/shared/port-rpc.ts`）。
///
/// renderer 与 utility process（agent host、terminal host）、以及已配对设备到 agent host
/// 的通道，都用这套信封：请求/响应带自增 `id`，事件单向推送。
library;

import 'dart:convert';

import 'json.dart';

/// 端口错误码。枚举列出已知值；线格式的 `code` 仍保留为字符串，以兼容更新版本的主机。
enum PortErrorCode {
  invalidParams('invalid_params'),
  unknownMethod('unknown_method'),
  unsupported('unsupported'),
  notFound('not_found'),
  busy('busy'),
  restricted('restricted'),
  forbidden('forbidden'),
  terminalNotAllowed('terminal_not_allowed'),
  agentUnavailable('agent_unavailable'),
  authRequired('auth_required'),
  agentError('agent_error'),
  gitError('git_error'),
  conflict('conflict'),
  hostRestarted('host_restarted'),
  windowRevoked('window_revoked'),
  unavailable('unavailable'),
  hostOffline('host_offline'),
  hostUnknown('host_unknown'),
  timeout('timeout'),
  internal('internal');

  const PortErrorCode(this.wireName);

  final String wireName;

  static PortErrorCode? fromWire(String value) {
    for (final code in values) {
      if (code.wireName == value) return code;
    }
    return null;
  }
}

/// 主机返回的结构化错误。
class PortError {
  const PortError({
    required this.code,
    required this.message,
    this.log,
    this.data,
  });

  factory PortError.fromCode(
    PortErrorCode code,
    String message, {
    String? log,
    Object? data,
  }) => PortError(code: code.wireName, message: message, log: log, data: data);

  factory PortError.fromJson(JsonMap json) => PortError(
    code: jsonString(json, 'code'),
    message: jsonString(json, 'message'),
    log: jsonStringOrNull(json, 'log'),
    data: json['data'],
  );

  /// 错误码的线格式字符串，例如 `invalid_params`。
  final String code;
  final String message;

  /// 用户语言之外的英文原文，供日志使用。
  final String? log;
  final Object? data;

  /// 已知错误码；主机新增的错误码返回 null。
  PortErrorCode? get codeKind => PortErrorCode.fromWire(code);

  JsonMap toJson() {
    final json = <String, Object?>{'code': code, 'message': message};
    withOptional(json, 'log', log);
    withOptional(json, 'data', data);
    return json;
  }
}

/// 渲染端经由工具进程端口发出的消息。
sealed class ToPortMessage {
  const ToPortMessage();

  factory ToPortMessage.fromJson(JsonMap json) {
    switch (json['type']) {
      case 'request':
        return PortRequest(
          id: jsonInt(json, 'id'),
          method: jsonString(json, 'method'),
          params: json['params'],
        );
      case 'notify':
        return PortNotify(
          method: jsonString(json, 'method'),
          params: json['params'],
        );
      default:
        throw FormatException('Unknown ToPort message type: ${json['type']}');
    }
  }

  JsonMap toJson();

  static ToPortMessage decode(Object? value) =>
      ToPortMessage.fromJson(jsonValueMap(value, r'$'));
}

/// 需要主机回复的请求。
final class PortRequest extends ToPortMessage {
  const PortRequest({
    required this.id,
    required this.method,
    required this.params,
  });

  final int id;
  final String method;
  final Object? params;

  @override
  JsonMap toJson() => {
    'type': 'request',
    'id': id,
    'method': method,
    ...withOptional({}, 'params', params),
  };
}

/// 单向通知，不期待回复。
final class PortNotify extends ToPortMessage {
  const PortNotify({required this.method, required this.params});

  final String method;
  final Object? params;

  @override
  JsonMap toJson() => {
    'type': 'notify',
    'method': method,
    ...withOptional({}, 'params', params),
  };
}

/// 主机发回渲染端的消息。
sealed class FromPortMessage {
  const FromPortMessage();

  factory FromPortMessage.fromJson(JsonMap json) {
    switch (json['type']) {
      case 'response':
        return PortResponse(id: jsonInt(json, 'id'), result: json['result']);
      case 'error':
        return PortErrorResponse(
          id: jsonInt(json, 'id'),
          error: PortError.fromJson(jsonMap(json, 'error')),
        );
      case 'event':
        return PortEvent(event: json['event']);
      default:
        throw FormatException('Unknown FromPort message type: ${json['type']}');
    }
  }

  JsonMap toJson();

  static FromPortMessage decode(Object? value) =>
      FromPortMessage.fromJson(jsonValueMap(value, r'$'));
}

/// 对请求的成功响应。
final class PortResponse extends FromPortMessage {
  const PortResponse({required this.id, required this.result});

  final int id;
  final Object? result;

  @override
  JsonMap toJson() => {'type': 'response', 'id': id, 'result': result};
}

/// 对请求的错误响应。
final class PortErrorResponse extends FromPortMessage {
  const PortErrorResponse({required this.id, required this.error});

  final int id;
  final PortError error;

  @override
  JsonMap toJson() => {'type': 'error', 'id': id, 'error': error.toJson()};
}

/// 主机主动推送的事件。`event` 保持原始 JSON，由上层按事件类型解码。
final class PortEvent extends FromPortMessage {
  const PortEvent({required this.event});

  final Object? event;

  @override
  JsonMap toJson() => {'type': 'event', 'event': event};
}

/// 端口连接状态。
enum PortConnectionState {
  connected('connected'),

  /// 主机重启或会话丢失，重连后需重新读取界面数据。
  reconnecting('reconnecting'),

  /// 远端客户端连接断开，但主机仍在继续其会话。
  resuming('resuming'),

  failed('failed'),

  /// 主进程撤销了该窗口的 IPC 访问权限，直到窗口重新加载。
  revoked('revoked');

  const PortConnectionState(this.wireName);

  final String wireName;

  static PortConnectionState fromWire(String value) => values.firstWhere(
    (state) => state.wireName == value,
    orElse: () => throw FormatException('Unknown PortConnectionState: $value'),
  );
}

/// 到达渲染端的端口错误：保留错误码，可直接作为异常抛出。
class PortRequestError implements Exception {
  PortRequestError({
    required this.code,
    required this.message,
    this.log,
    this.data,
  });

  factory PortRequestError.fromPortError(PortError error) => PortRequestError(
    code: error.code,
    message: error.message,
    log: error.log,
    data: error.data,
  );

  final String code;
  final String message;
  final String? log;
  final Object? data;

  PortErrorCode? get codeKind => PortErrorCode.fromWire(code);

  @override
  String toString() {
    if (message.trim().isNotEmpty) return message;
    return code.isNotEmpty ? code : 'PortRequestError';
  }
}

/// 判断值是否形如 [PortError]（普通 JSON 对象，含字符串 `code` 与 `message`）。
bool isPortError(Object? value) =>
    value is Map && value['code'] is String && value['message'] is String;

/// 读取错误值上的 `code` 字段。
String? portErrorCode(Object? error) {
  if (error is Map && error['code'] is String) return error['code'] as String;
  return null;
}

/// 从任意错误值中提取可读消息，永不会得到 `[object Object]`。
///
/// 与 Kettu `formatPortErrorMessage` 保持相同的优先级：字符串、异常对象、
/// PortError 对象、普通对象字段、嵌套 error、code、JSON 序列化、最后兜底。
String formatPortErrorMessage(Object? error) {
  if (error is String) return error;
  if (error is PortRequestError) {
    if (error.message.trim().isNotEmpty) return error.message;
    return error.code.isNotEmpty ? error.code : 'Unknown error';
  }
  if (error is PortError) {
    if (error.message.trim().isNotEmpty) return error.message;
    final log = error.log;
    if (log != null && log.trim().isNotEmpty) return log;
    return error.code.isNotEmpty ? error.code : 'Unknown error';
  }
  if (isPortError(error)) {
    final map = error as Map;
    final message = map['message'] as String;
    if (message.trim().isNotEmpty) return message;
    final log = map['log'];
    if (log is String && log.trim().isNotEmpty) return log;
    final code = map['code'] as String;
    return code.isNotEmpty ? code : 'Unknown error';
  }
  if (error is Exception || error is Error) {
    final text = error.toString();
    if (text.trim().isNotEmpty) return text;
    final code = portErrorCode(error);
    return code ?? 'Unknown error';
  }
  if (error is Map) {
    for (final key in const ['message', 'reason', 'log', 'detail']) {
      final value = error[key];
      if (value is String && value.trim().isNotEmpty) return value;
    }
    if (error['error'] != null && error['error'] != error) {
      final nested = formatPortErrorMessage(error['error']);
      if (nested.trim().isNotEmpty && nested != '[object Object]') {
        return nested;
      }
    }
    final code = error['code'];
    if (code is String && code.trim().isNotEmpty) return code;
    try {
      final serialized = jsonEncode(error);
      if (serialized.isNotEmpty && serialized != '{}') return serialized;
    } on Object {
      // 忽略循环引用等无法序列化的结构，回退到安全文案。
    }
    return 'Unknown error';
  }
  return error == null ? 'Unknown error' : error.toString();
}
