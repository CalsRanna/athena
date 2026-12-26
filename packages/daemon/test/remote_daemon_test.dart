import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:athena_daemon/athena_daemon.dart';
import 'package:athena_fake_agent/athena_fake_agent.dart';
import 'package:athena_remote_host/athena_remote_host.dart';
import 'package:test/test.dart';

class _FrameQueue {
  _FrameQueue(this.socket) {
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

  Future<String> nextFrame() {
    if (_frames.isNotEmpty) return Future.value(_frames.removeAt(0));
    if (_closed) return Future.error(StateError('closed'));
    final completer = Completer<String>();
    _waiters.add(completer);
    return completer.future.timeout(const Duration(seconds: 3));
  }
}

class _LocalClient {
  _LocalClient(this.socket) {
    socket.listen((Object? data) {
      final message = FromPortMessage.decode(jsonDecode(data! as String));
      switch (message) {
        case PortResponse(:final id, :final result):
          _pending.remove(id)?.complete(result);
        case PortErrorResponse(:final id, :final error):
          _pending.remove(id)?.completeError(error);
        case PortEvent():
          break;
      }
    });
  }

  final WebSocket socket;
  final Map<int, Completer<Object?>> _pending = {};
  int _nextId = 0;

  Future<Object?> request(String method, Object? params) {
    final id = ++_nextId;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    socket.add(
      jsonEncode(PortRequest(id: id, method: method, params: params).toJson()),
    );
    return completer.future.timeout(const Duration(seconds: 3));
  }
}

class _RemoteClient {
  _RemoteClient(this.socket) : _frames = _FrameQueue(socket);

  final WebSocket socket;
  final _FrameQueue _frames;
  late RemoteCipher cipher;
  int clientSeq = 0;
  int serverSeq = 0;
  int _requestId = 0;

  Future<void> handshake(String pairingId, String secret) async {
    const clientNonce = '0123456789abcdef0123456789abcdef';
    socket.add(
      jsonEncode({
        'type': 'hello',
        'pairingId': pairingId,
        'clientNonce': clientNonce,
      }),
    );
    final challenge =
        jsonDecode(await _frames.nextFrame()) as Map<String, Object?>;
    cipher = RemoteCipher(
      secret: utf8.encode(secret),
      clientNonce: clientNonce,
      serverNonce: challenge['serverNonce']! as String,
    );
    socket.add(cipher.encrypt(jsonEncode({'type': 'auth'}), seq: clientSeq++));
    final ready = await nextMessage();
    expect(ready['type'], 'ready');
  }

  Future<Map<String, Object?>> nextMessage() async {
    final frame = await _frames.nextFrame();
    return jsonDecode(cipher.decrypt(frame, expectedSeq: serverSeq++))
        as Map<String, Object?>;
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
      final message = await nextMessage();
      if (message['type'] == 'event') continue;
      if (message['id'] == id) return message;
    }
  }
}

void main() {
  test('phone pairs over LAN and approves through encrypted channel', () async {
    final temp = await Directory.systemTemp.createTemp('athena-remote-');
    addTearDown(() => temp.delete(recursive: true));
    final agentHost = AgentHost(
      drivers: {
        'fake': FakeAgentDriver(
          agent: const FakeAgent(chunkDelay: Duration.zero),
        ),
      },
    );
    addTearDown(agentHost.close);
    final daemon = await DaemonServer.start(
      token: 'remote-token',
      agentHost: agentHost,
      remoteBindAddress: '127.0.0.1',
      remotePort: 0,
      routineStorePath: '${temp.path}/routines.json',
      workflowStorePath: '${temp.path}/workflows.json',
      artifactStorePath: '${temp.path}/artifacts.json',
      artifactExportDir: '${temp.path}/exports',
      artifactPublishedDir: '${temp.path}/published',
      extensionsDir: '${temp.path}/extensions',
    );
    addTearDown(daemon.close);

    final localSocket = await WebSocket.connect(
      daemon.wsUri.toString(),
      headers: {'Authorization': 'Bearer ${daemon.token}'},
    );
    addTearDown(localSocket.close);
    final local = _LocalClient(localSocket);

    final beforeStatus = await local.request(
      HostMethods.remoteStatus,
      const {},
    );
    expect(
      RemoteStatus.fromJson(jsonValueMap(beforeStatus, r'$')).running,
      isFalse,
    );

    final offerRaw = await local.request(
      HostMethods.remoteCreatePairing,
      const {},
    );
    final offer = RemotePairingOffer.fromJson(
      jsonValueMap(offerRaw, r'$.offer'),
    );
    expect(offer.url, contains('?pair=${offer.id}#key='));
    final secret = Uri.parse(offer.url).fragment.split('key=').last;
    final port = Uri.parse(offer.url).port;

    // 手机端扫码打开 Web 客户端页面。
    final http = HttpClient();
    addTearDown(http.close);
    final pageResponse = await (await http.getUrl(
      Uri.parse('http://127.0.0.1:$port/'),
    )).close();
    expect(pageResponse.statusCode, 200);
    expect(
      await pageResponse.transform(utf8.decoder).join(),
      contains('Athena 远程审批'),
    );

    final remoteSocket = await WebSocket.connect(
      'ws://127.0.0.1:$port/remote?pair=${offer.id}',
    );
    addTearDown(remoteSocket.close);
    final remote = _RemoteClient(remoteSocket);
    await remote.handshake(offer.id, secret);

    // 本地创建会话，手机端通过加密请求列出会话。
    final createRaw = await local.request(
      HostMethods.sessionsCreate,
      const SessionsCreateParams(
        agentId: 'fake',
        projectPath: null,
        prompt: [TextUserContent(text: '确认部署')],
      ).toJson(),
    );
    final created = SessionSummary.fromJson(
      jsonValueMap(createRaw, r'$.create'),
    );

    final listResponse = await remote.request('sessions.list', const {});
    expect(listResponse['type'], 'response');
    final sessions = [
      for (final item in jsonValueList(listResponse['result'], r'$'))
        SessionSummary.fromJson(jsonValueMap(item, r'$[]')),
    ];
    expect(sessions.single.id, created.id);

    // 广播事件经加密通道送达手机端。
    await local.request(
      HostMethods.sessionsCreate,
      const SessionsCreateParams(
        agentId: 'fake',
        projectPath: null,
        title: '事件测试',
      ).toJson(),
    );
    final events = <Map<String, Object?>>[];
    while (events.isEmpty) {
      final message = await remote.nextMessage();
      if (message['type'] == 'event') {
        events.add((message['event']! as Map).cast<String, Object?>());
      }
    }
    expect(
      events.map((event) => event['type']),
      contains(anyOf('session.summary', 'session.patches')),
    );

    // 白名单外的本地方法被拒绝。
    final denied = await remote.request('agents.list', const {});
    expect(denied['type'], 'error');
    expect('${denied['message']}', contains('不允许'));

    final statusRaw = await local.request(HostMethods.remoteStatus, const {});
    final status = RemoteStatus.fromJson(jsonValueMap(statusRaw, r'$.status'));
    expect(status.running, isTrue);
    expect(status.pairedConnections, 1);
    expect(status.url, startsWith('http://'));

    final secondOfferRaw = await local.request(
      HostMethods.remoteCreatePairing,
      const {},
    );
    expect(secondOfferRaw, isNotNull);
    await local.request(HostMethods.remoteCancelPairing, const {});
    final afterCancel = await local.request(HostMethods.remoteStatus, const {});
    expect(
      RemoteStatus.fromJson(jsonValueMap(afterCancel, r'$')).pairing,
      isNull,
    );
  });

  test('pairs through a self-hosted relay', () async {
    final temp = await Directory.systemTemp.createTemp('athena-relay-');
    addTearDown(() => temp.delete(recursive: true));
    final relay = RelayServer(
      host: '127.0.0.1',
      port: 0,
      token: 'relay-secret',
    );
    await relay.start();
    addTearDown(relay.close);
    final daemon = await DaemonServer.start(
      token: 'relay-token',
      remoteBindAddress: '127.0.0.1',
      remotePort: 0,
      routineStorePath: '${temp.path}/routines.json',
      workflowStorePath: '${temp.path}/workflows.json',
      artifactStorePath: '${temp.path}/artifacts.json',
      artifactExportDir: '${temp.path}/exports',
      artifactPublishedDir: '${temp.path}/published',
      extensionsDir: '${temp.path}/extensions',
    );
    addTearDown(daemon.close);
    final localSocket = await WebSocket.connect(
      daemon.wsUri.toString(),
      headers: {'Authorization': 'Bearer ${daemon.token}'},
    );
    addTearDown(localSocket.close);
    final local = _LocalClient(localSocket);
    final configuredRaw = await local.request(
      HostMethods.remoteConfigure,
      RemoteConfigureParams(
        relayUrl: 'http://127.0.0.1:${relay.boundPort}',
        relayToken: 'relay-secret',
      ).toJson(),
    );
    final configured = RemoteStatus.fromJson(
      jsonValueMap(configuredRaw, r'$.remoteConfigure'),
    );
    expect(configured.running, isTrue);
    expect(configured.relayUrl, startsWith('http://127.0.0.1:'));
    final offerRaw = await local.request(
      HostMethods.remoteCreatePairing,
      const {},
    );
    final offer = RemotePairingOffer.fromJson(
      jsonValueMap(offerRaw, r'$.offer'),
    );
    final uri = Uri.parse(offer.url);
    expect(uri.port, relay.boundPort);
    expect(uri.path, '/client');
    final channel = uri.queryParameters['channel']!;
    final secret = uri.fragment.split('key=').last;

    final remoteSocket = await WebSocket.connect(
      'ws://127.0.0.1:${relay.boundPort}/relay'
      '?channel=$channel&role=client',
    );
    addTearDown(remoteSocket.close);
    final remote = _RemoteClient(remoteSocket);
    await remote.handshake(offer.id, secret);
    final list = await remote.request('sessions.list', const {});
    expect(list['type'], 'response');
    expect(list['result'], isA<List<Object?>>());
  });
}
