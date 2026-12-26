import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_remote_host/athena_remote_host.dart';
import 'package:test/test.dart';

class _TestClient {
  _TestClient(this.socket) {
    socket.listen(
      (Object? data) {
        final text = data! as String;
        if (_waiters.isNotEmpty) {
          _waiters.removeAt(0).complete(text);
        } else {
          _frames.add(text);
        }
      },
      onDone: () {
        _closed = true;
        for (final waiter in _waiters) {
          if (!waiter.isCompleted) {
            waiter.completeError(StateError('closed'));
          }
        }
        _waiters.clear();
      },
    );
  }

  final WebSocket socket;
  final List<String> _frames = [];
  final List<Completer<String>> _waiters = [];
  bool _closed = false;
  late RemoteCipher cipher;
  int clientSeq = 0;
  int serverSeq = 0;
  int _requestId = 0;
  final List<Object?> events = [];

  Future<String> nextFrame() {
    if (_frames.isNotEmpty) return Future.value(_frames.removeAt(0));
    if (_closed) return Future.error(StateError('closed'));
    final completer = Completer<String>();
    _waiters.add(completer);
    return completer.future.timeout(const Duration(seconds: 2));
  }

  Future<void> handshake(RemotePairingData pairing, String secret) async {
    const clientNonce = '0123456789abcdef0123456789abcdef';
    socket.add(
      jsonEncode({
        'type': 'hello',
        'pairingId': pairing.id,
        'clientNonce': clientNonce,
      }),
    );
    final challenge = jsonDecode(await nextFrame()) as Map<String, Object?>;
    expect(challenge['type'], 'challenge');
    cipher = RemoteCipher(
      secret: utf8.encode(secret),
      clientNonce: clientNonce,
      serverNonce: challenge['serverNonce']! as String,
    );
    socket.add(cipher.encrypt(jsonEncode({'type': 'auth'}), seq: clientSeq++));
    final readyFrame = await nextFrame();
    final ready = jsonDecode(
      cipher.decrypt(readyFrame, expectedSeq: serverSeq++),
    ) as Map<String, Object?>;
    expect(ready['type'], 'ready');
  }

  Future<Object?> request(String method, Map<String, Object?> params) async {
    final id = ++_requestId;
    socket.add(
      cipher.encrypt(
        jsonEncode({
          'type': 'request',
          'id': id,
          'method': method,
          'params': params,
        }),
        seq: clientSeq++,
      ),
    );
    while (true) {
      final frame = await nextFrame();
      final message = jsonDecode(
        cipher.decrypt(frame, expectedSeq: serverSeq++),
      ) as Map<String, Object?>;
      if (message['type'] == 'event') {
        events.add(message['event']);
        continue;
      }
      if (message['id'] == id) return message;
    }
  }
}

void main() {
  late RemoteHost host;
  var now = 1767225600000;
  final calls = <(String, Map<String, Object?>)>[];

  setUp(() async {
    now = 1767225600000;
    calls.clear();
    host = RemoteHost(
      bindAddress: '127.0.0.1',
      port: 0,
      now: () => now,
      rpc: (method, params) async {
        calls.add((method, params));
        if (method == 'sessions.list') {
          return [
            {'id': 's1', 'title': '远程测试'},
          ];
        }
        if (method == 'permissions.respond') return null;
        throw StateError('method not allowed: $method');
      },
    );
    await host.start();
  });

  tearDown(() => host.close());

  Future<_TestClient> connect(
    RemotePairingData pairing, {
    String? secret,
  }) async {
    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${host.boundPort}/remote?pair=${pairing.id}',
    );
    final client = _TestClient(socket);
    addTearDown(() async {
      await client.socket.close();
    });
    await client.handshake(pairing, secret ?? pairing.secret);
    return client;
  }

  test('creates pairing offer and serves the web client', () async {
    final pairing = await host.createPairing();
    expect(pairing.url, startsWith('http://'));
    expect(pairing.url, contains('?pair=${pairing.id}#key=${pairing.secret}'));
    expect(pairing.code, matches(RegExp(r'^\d{6}$')));
    expect(pairing.expiresAt, now + const Duration(minutes: 5).inMilliseconds);
    expect(host.currentPairing?.id, pairing.id);

    final client = HttpClient();
    addTearDown(client.close);
    final response = await (await client.getUrl(
      Uri.parse('http://127.0.0.1:${host.boundPort}/'),
    )).close();
    expect(response.statusCode, 200);
    final html = await response.transform(utf8.decoder).join();
    expect(html, contains('Athena 远程审批'));
    expect(html, contains('function hmac'));
    expect(html, contains('permissions.respond'));
    expect(html, contains('manifest.webmanifest'));
    expect(html, contains("serviceWorker.register('/sw.js')"));

    Future<String> get(String path) async {
      final res = await (await client.getUrl(
        Uri.parse('http://127.0.0.1:${host.boundPort}$path'),
      )).close();
      expect(res.statusCode, 200);
      return res.transform(utf8.decoder).join();
    }

    final manifest = await get('/manifest.webmanifest');
    expect(manifest, contains('standalone'));
    expect(manifest, contains('icon.svg'));
    final sw = await get('/sw.js');
    expect(sw, contains('athena-remote-v1'));
    expect(await get('/icon.svg'), contains('<svg'));
  });

  test('performs encrypted handshake, requests and events', () async {
    final pairing = await host.createPairing();
    final client = await connect(pairing);
    expect(host.pairedConnections, 1);

    host.publishEvent({
      'type': 'session.summary',
      'summary': {'id': 's1'},
    });
    final response =
        await client.request('sessions.list', const {}) as Map<String, Object?>;
    expect(response['type'], 'response');
    expect((response['result']! as List).single, containsPair('title', '远程测试'));
    expect(client.events.single, containsPair('type', 'session.summary'));

    final respond = await client.request('permissions.respond', const {
      'sessionId': 's1',
      'requestId': 'p1',
      'optionId': 'allow',
    }) as Map<String, Object?>;
    expect(respond['type'], 'response');
    expect(calls.last.$1, 'permissions.respond');

    // 配对二维码一次性使用。
    expect(host.currentPairing, isNull);
  });

  test('rejects a wrong pairing secret', () async {
    final pairing = await host.createPairing();
    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${host.boundPort}/remote?pair=${pairing.id}',
    );
    final client = _TestClient(socket);
    addTearDown(socket.close);
    const clientNonce = 'ffffffffffffffffffffffffffffffff';
    socket.add(
      jsonEncode({
        'type': 'hello',
        'pairingId': pairing.id,
        'clientNonce': clientNonce,
      }),
    );
    final challenge = jsonDecode(await client.nextFrame()) as Map;
    final wrong = RemoteCipher(
      secret: utf8.encode('wrong-secret'),
      clientNonce: clientNonce,
      serverNonce: challenge['serverNonce']! as String,
    );
    socket.add(wrong.encrypt(jsonEncode({'type': 'auth'}), seq: 0));
    final error = jsonDecode(await client.nextFrame()) as Map;
    expect(error['type'], 'error');
    expect(error['message'], contains('验证失败'));
    expect(host.pairedConnections, 0);
  });

  test('rejects expired or unknown pairings', () async {
    final pairing = await host.createPairing();
    now += const Duration(minutes: 6).inMilliseconds;
    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${host.boundPort}/remote?pair=${pairing.id}',
    );
    addTearDown(socket.close);
    socket.add(
      jsonEncode({
        'type': 'hello',
        'pairingId': pairing.id,
        'clientNonce': '0123456789abcdef0123456789abcdef',
      }),
    );
    final frame = await socket.first;
    final error = jsonDecode(frame! as String) as Map;
    expect(error['type'], 'error');
    expect(error['message'], contains('配对已失效'));

    final another = await host.createPairing();
    host.cancelPairing();
    expect(host.currentPairing, isNull);
    expect(another.id, isNotEmpty);
  });

  test('round-trips encrypted frames', () {
    final cipher = RemoteCipher(
      secret: utf8.encode('secret'),
      clientNonce: 'c',
      serverNonce: 's',
    );
    final encrypted = cipher.encrypt('{"hello":"世界"}', seq: 3);
    expect(
      RemoteCipher(
        secret: utf8.encode('secret'),
        clientNonce: 'c',
        serverNonce: 's',
      ).decrypt(encrypted, expectedSeq: 3),
      '{"hello":"世界"}',
    );
    expect(
      () => cipher.decrypt(encrypted, expectedSeq: 4),
      throwsA(isA<RemoteCipherException>()),
    );
    final tampered = jsonDecode(encrypted) as Map<String, Object?>;
    tampered['c'] = base64Encode([1, 2, 3]);
    expect(
      () => cipher.decrypt(jsonEncode(tampered), expectedSeq: 3),
      throwsA(isA<RemoteCipherException>()),
    );
  });
}
