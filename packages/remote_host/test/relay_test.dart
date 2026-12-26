import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_remote_host/athena_remote_host.dart';
import 'package:test/test.dart';

class _Client {
  _Client(this.socket) {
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
  late RemoteCipher cipher;
  int clientSeq = 0;
  int serverSeq = 0;
  int _requestId = 0;

  Future<String> nextFrame() {
    if (_frames.isNotEmpty) return Future.value(_frames.removeAt(0));
    final completer = Completer<String>();
    _waiters.add(completer);
    return completer.future.timeout(const Duration(seconds: 3));
  }

  Future<void> handshake(String pairingId, String secret) async {
    const clientNonce = '0123456789abcdef0123456789abcdef';
    socket.add(
      jsonEncode({
        'type': 'hello',
        'pairingId': pairingId,
        'clientNonce': clientNonce,
      }),
    );
    final challenge = jsonDecode(await nextFrame()) as Map<String, Object?>;
    cipher = RemoteCipher(
      secret: utf8.encode(secret),
      clientNonce: clientNonce,
      serverNonce: challenge['serverNonce']! as String,
    );
    socket.add(cipher.encrypt(jsonEncode({'type': 'auth'}), seq: clientSeq++));
    final ready = jsonDecode(
      cipher.decrypt(await nextFrame(), expectedSeq: serverSeq++),
    ) as Map<String, Object?>;
    expect(ready['type'], 'ready');
  }

  Future<Map<String, Object?>> request(
    String method,
    Map<String, Object?> params,
  ) async {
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
      final message = jsonDecode(
        cipher.decrypt(await nextFrame(), expectedSeq: serverSeq++),
      ) as Map<String, Object?>;
      if (message['type'] == 'event') continue;
      if (message['id'] == id) return message;
    }
  }
}

void main() {
  late RelayServer relay;
  late RemoteHost host;

  setUp(() async {
    relay = RelayServer(host: '127.0.0.1', port: 0, token: 'relay-token');
    await relay.start();
    host = RemoteHost(
      bindAddress: '127.0.0.1',
      port: 0,
      relay: RemoteRelayConfig.fromUrl(
        'http://127.0.0.1:${relay.boundPort}',
        token: 'relay-token',
      ),
      rpc: (method, params) async {
        if (method == 'sessions.list') {
          return [
            {'id': 's1', 'title': '经中继的会话'},
          ];
        }
        throw StateError('unexpected method: $method');
      },
    );
  });

  tearDown(() async {
    await host.close();
    await relay.close();
  });

  test('relays encrypted remote traffic over a self-hosted relay', () async {
    final pairing = await host.createPairing();
    expect(
      pairing.url,
      startsWith('http://127.0.0.1:${relay.boundPort}/client?channel='),
    );
    final uri = Uri.parse(pairing.url);
    final channel = uri.queryParameters['channel']!;
    final pair = uri.queryParameters['pair']!;
    final secret = uri.fragment.split('key=').last;
    expect(pair, pairing.id);

    final http = HttpClient();
    addTearDown(http.close);
    final page = await (await http.getUrl(
      Uri.parse('http://127.0.0.1:${relay.boundPort}/client'),
    )).close();
    expect(page.statusCode, 200);
    final html = await page.transform(utf8.decoder).join();
    expect(html, contains('Athena 远程审批'));
    expect(html, contains('relayChannel'));
    expect(html, contains('manifest.webmanifest'));
    final manifest = await (await http.getUrl(
      Uri.parse('http://127.0.0.1:${relay.boundPort}/manifest.webmanifest'),
    )).close();
    expect(manifest.statusCode, 200);
    expect(
      await manifest.transform(utf8.decoder).join(),
      contains('standalone'),
    );
    final sw = await (await http.getUrl(
      Uri.parse('http://127.0.0.1:${relay.boundPort}/sw.js'),
    )).close();
    expect(sw.statusCode, 200);

    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${relay.boundPort}/relay?channel=$channel&role=client',
    );
    final client = _Client(socket);
    addTearDown(socket.close);
    await client.handshake(pair, secret);

    final response = await client.request('sessions.list', const {});
    expect(response['type'], 'response');
    expect(((response['result']! as List).single as Map)['title'], '经中继的会话');
  });

  test('rejects relay host without the right token', () async {
    await expectLater(
      WebSocket.connect(
        'ws://127.0.0.1:${relay.boundPort}/relay'
        '?channel=abc&role=host&token=wrong',
      ),
      throwsA(isA<WebSocketException>()),
    );
  });
}
