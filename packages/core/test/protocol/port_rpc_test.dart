import 'dart:convert';

import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

/// 模拟一次 JSON 线路传输。
Object? _roundTripJson(Object? value) => jsonDecode(jsonEncode(value));

void main() {
  group('PortError', () {
    test('round-trips through JSON', () {
      const error = PortError(
        code: 'invalid_params',
        message: 'host is not a valid SSH host',
        log: 'invalid SSH host',
        data: {'field': 'host'},
      );

      final decoded = PortError.fromJson(
        _roundTripJson(error.toJson())! as Map<String, Object?>,
      );
      expect(decoded.toJson(), error.toJson());
      expect(decoded.codeKind, PortErrorCode.invalidParams);
    });

    test('omits absent optional fields', () {
      const error = PortError(code: 'timeout', message: 'Timed out');
      expect(error.toJson(), {'code': 'timeout', 'message': 'Timed out'});
    });

    test('keeps unknown error codes as raw strings', () {
      final error = PortError.fromJson({
        'code': 'future_code',
        'message': 'from a newer host',
      });
      expect(error.code, 'future_code');
      expect(error.codeKind, isNull);
    });
  });

  group('ToPortMessage', () {
    test('round-trips request', () {
      const message = PortRequest(
        id: 7,
        method: 'sessions.watch',
        params: {'sessionId': 's1'},
      );
      final wire = _roundTripJson(message.toJson())! as Map<String, Object?>;
      final decoded = ToPortMessage.decode(wire) as PortRequest;
      expect(decoded.toJson(), message.toJson());
      expect(decoded.id, 7);
      expect(decoded.method, 'sessions.watch');
    });

    test('round-trips notify without params', () {
      const message = PortNotify(method: 'ping', params: null);
      final wire = _roundTripJson(message.toJson())! as Map<String, Object?>;
      expect(wire.containsKey('params'), isFalse);
      final decoded = ToPortMessage.decode(wire) as PortNotify;
      expect(decoded.method, 'ping');
      expect(decoded.params, isNull);
    });

    test('rejects unknown message type', () {
      expect(
        () => ToPortMessage.decode({'type': 'bogus'}),
        throwsFormatException,
      );
    });
  });

  group('FromPortMessage', () {
    test('round-trips response', () {
      const message = PortResponse(id: 3, result: {'ok': true});
      final wire = _roundTripJson(message.toJson())! as Map<String, Object?>;
      final decoded = FromPortMessage.decode(wire) as PortResponse;
      expect(decoded.toJson(), message.toJson());
    });

    test('round-trips error response', () {
      const message = PortErrorResponse(
        id: 4,
        error: PortError(code: 'not_found', message: 'no such session'),
      );
      final wire = _roundTripJson(message.toJson())! as Map<String, Object?>;
      final decoded = FromPortMessage.decode(wire) as PortErrorResponse;
      expect(decoded.toJson(), message.toJson());
      expect(decoded.error.codeKind, PortErrorCode.notFound);
    });

    test('round-trips event', () {
      const message = PortEvent(event: {'type': 'session.removed'});
      final wire = _roundTripJson(message.toJson())! as Map<String, Object?>;
      final decoded = FromPortMessage.decode(wire) as PortEvent;
      expect(decoded.toJson(), message.toJson());
    });
  });

  test('PortConnectionState maps wire names', () {
    for (final state in PortConnectionState.values) {
      expect(PortConnectionState.fromWire(state.wireName), state);
    }
  });

  group('PortRequestError', () {
    test('toString prefers the message then the code', () {
      expect(
        PortRequestError(code: 'timeout', message: 'Timed out').toString(),
        'Timed out',
      );
      expect(
        PortRequestError(code: 'timeout', message: '').toString(),
        'timeout',
      );
    });

    test('fromPortError keeps code, message and data', () {
      const error = PortError(
        code: 'conflict',
        message: 'changed since read',
        data: {'rev': 2},
      );
      final requestError = PortRequestError.fromPortError(error);
      expect(requestError.code, 'conflict');
      expect(requestError.codeKind, PortErrorCode.conflict);
      expect(requestError.data, {'rev': 2});
    });
  });

  group('formatPortErrorMessage', () {
    test('matches Kettu extraction precedence', () {
      expect(
        formatPortErrorMessage({
          'name': 'PortRequestError',
          'code': 'invalid_params',
          'message': 'host is not a valid SSH host',
        }),
        'host is not a valid SSH host',
      );
      expect(
        formatPortErrorMessage({'code': 'timeout', 'message': ''}),
        'timeout',
      );
      expect(
        formatPortErrorMessage({'reason': 'Socket closed'}),
        'Socket closed',
      );
      expect(
        formatPortErrorMessage({
          'error': {'message': 'Nested failure'},
        }),
        'Nested failure',
      );
      expect(formatPortErrorMessage(<String, Object?>{}), 'Unknown error');
      expect(formatPortErrorMessage('plain string'), 'plain string');
    });

    test('prefers PortError message, then log, then code', () {
      expect(
        formatPortErrorMessage(
          const PortError(code: 'internal', message: 'boom'),
        ),
        'boom',
      );
      expect(
        formatPortErrorMessage(
          const PortError(code: 'internal', message: '', log: 'english log'),
        ),
        'english log',
      );
      expect(
        formatPortErrorMessage(const PortError(code: 'internal', message: '')),
        'internal',
      );
    });
  });

  test('DaemonEndpoint round-trips and builds the ws URI', () {
    const endpoint = DaemonEndpoint(
      host: '127.0.0.1',
      port: 4567,
      token: 'secret',
      pid: 42,
    );
    final decoded = DaemonEndpoint.fromJson(
      _roundTripJson(endpoint.toJson())! as Map<String, Object?>,
    );
    expect(decoded.toJson(), endpoint.toJson());
    expect(decoded.wsUri.toString(), 'ws://127.0.0.1:4567/ws');
  });

  test('AgentProtocol round-trips every wire name', () {
    for (final protocol in AgentProtocol.values) {
      expect(AgentProtocol.fromWire(protocol.wireName), protocol);
    }
    expect(() => AgentProtocol.fromWire('unknown'), throwsFormatException);
  });
}
