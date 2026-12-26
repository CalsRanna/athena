import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:athena_daemon/athena_daemon.dart';
import 'package:athena_fake_agent/athena_fake_agent.dart';
import 'package:test/test.dart';

class _TestClient {
  _TestClient(this.socket) {
    socket.listen((Object? data) {
      final message = FromPortMessage.decode(jsonDecode(data! as String));
      switch (message) {
        case PortResponse(:final id, :final result):
          _pending.remove(id)?.complete(result);
        case PortErrorResponse(:final id, :final error):
          _pending.remove(id)?.completeError(error);
        case PortEvent(:final event):
          final hostEvent = HostEvent.fromJson(jsonValueMap(event, r'$.event'));
          events.add(hostEvent);
          _eventController.add(hostEvent);
      }
    });
  }

  final WebSocket socket;
  final Map<int, Completer<Object?>> _pending = {};
  final List<HostEvent> events = [];
  final StreamController<HostEvent> _eventController =
      StreamController<HostEvent>.broadcast();
  int _nextId = 0;

  Stream<HostEvent> get eventStream => _eventController.stream;

  Future<Object?> request(String method, Object? params) {
    final id = ++_nextId;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    socket.add(
      jsonEncode(PortRequest(id: id, method: method, params: params).toJson()),
    );
    return completer.future.timeout(const Duration(seconds: 2));
  }

  Future<void> close() async {
    await socket.close();
    await _eventController.close();
  }
}

Future<void> _waitForTurnDone(
  _TestClient client,
  Future<void> Function() action,
) async {
  final done = Completer<void>();
  var sawTurnEnd = false;
  final subscription = client.eventStream.listen((event) {
    if (event is SessionPatchesEvent &&
        event.batch.patches.any(
          (patch) => patch is EntryAddPatch && patch.entry is TurnEndEntry,
        )) {
      sawTurnEnd = true;
    }
    if (sawTurnEnd &&
        event is SessionSummaryEvent &&
        event.summary.status == SessionStatus.ready &&
        !done.isCompleted) {
      done.complete();
    }
  });
  await action();
  await done.future.timeout(const Duration(seconds: 2));
  await subscription.cancel();
}

void main() {
  late DaemonServer server;
  late Directory routineDir;

  setUp(() async {
    routineDir = await Directory.systemTemp.createTemp('athena-routines-');
    server = await DaemonServer.start(
      token: 'test-token',
      agentHost: AgentHost(
        drivers: {
          'fake': FakeAgentDriver(
            agent: const FakeAgent(chunkDelay: Duration.zero),
          ),
        },
      ),
      routineStorePath: '${routineDir.path}/routines.json',
      workflowStorePath: '${routineDir.path}/workflows.json',
      artifactStorePath: '${routineDir.path}/artifacts.json',
      artifactExportDir: '${routineDir.path}/exports',
      artifactPublishedDir: '${routineDir.path}/published',
      extensionsDir: '${routineDir.path}/extensions',
      sshTargetsPath: '${routineDir.path}/ssh_targets.json',
      reportsDir: '${routineDir.path}/reports',
      updateFeedPath: '${routineDir.path}/update_feed.json',
      updatesDir: '${routineDir.path}/updates',
    );
  });

  tearDown(() async {
    await server.close();
    if (await routineDir.exists()) await routineDir.delete(recursive: true);
  });

  test('rejects connections without the bearer token', () async {
    await expectLater(
      WebSocket.connect(server.wsUri.toString()),
      throwsA(anyOf(isA<WebSocketException>(), isA<SocketException>())),
    );
  });

  test('rejects connections with a wrong token', () async {
    await expectLater(
      WebSocket.connect(
        server.wsUri.toString(),
        headers: {'Authorization': 'Bearer wrong'},
      ),
      throwsA(anyOf(isA<WebSocketException>(), isA<SocketException>())),
    );
  });

  test('streams a fake agent session over WebSocket', () async {
    final socket = await WebSocket.connect(
      server.wsUri.toString(),
      headers: {'Authorization': 'Bearer ${server.token}'},
    );
    final client = _TestClient(socket);
    addTearDown(client.close);

    final listResult = await client.request(HostMethods.sessionsList, {});
    expect(listResult, isEmpty);

    final createResult = await client.request(
      HostMethods.sessionsCreate,
      const SessionsCreateParams(agentId: 'fake', projectPath: null).toJson(),
    );
    final summary = SessionSummary.fromJson(
      jsonValueMap(createResult, 'create'),
    );
    expect(summary.id, 's1');
    expect(summary.status, SessionStatus.ready);

    final openResult = await client.request(
      HostMethods.sessionsOpen,
      SessionIdParams(sessionId: summary.id).toJson(),
    );
    final initial = SessionSnapshot.fromJson(jsonValueMap(openResult, 'open'));
    expect(initial.entries, isEmpty);
    expect(initial.session.id, summary.id);
    expect(initial.session.projectPath, summary.projectPath);

    expect(
      await client.request(
        HostMethods.sessionsWatch,
        SessionIdParams(sessionId: summary.id).toJson(),
      ),
      isNull,
    );

    await _waitForTurnDone(client, () async {
      expect(
        await client.request(
          HostMethods.sessionsPrompt,
          SessionsPromptParams(
            sessionId: summary.id,
            content: const [TextUserContent(text: 'hello daemon')],
          ).toJson(),
        ),
        isNull,
      );
    });

    final snapshotResult = await client.request(
      HostMethods.sessionsSnapshot,
      SessionsSnapshotParams(sessionId: summary.id).toJson(),
    );
    final snapshot = SessionSnapshot.fromJson(
      jsonValueMap(snapshotResult, 'snapshot'),
    );
    expect(snapshot.entries.map((entry) => entry.kind).toList(), [
      'user',
      'thought',
      'tool',
      'agent',
      'turn_end',
    ]);
    expect(snapshot.session.status, SessionStatus.ready);
    expect(snapshot.session.title, 'hello daemon');
    expect(
      (snapshot.entries.last as TurnEndEntry).stopReason,
      StopReason.endTurn,
    );

    final finalList = await client.request(HostMethods.sessionsList, {});
    final summaries = decodeSessionSummaries(finalList);
    expect(summaries, hasLength(1));
    expect(summaries.single.id, summary.id);
    expect(summaries.single.title, 'hello daemon');

    final patchEvents = client.events.whereType<SessionPatchesEvent>().toList();
    expect(patchEvents, isNotEmpty);
    expect(patchEvents.last.batch.seq, snapshot.seq);
    expect(
      patchEvents.every((event) => event.batch.sessionId == summary.id),
      isTrue,
    );
  });

  test('lists agents through agents.list', () async {
    final socket = await WebSocket.connect(
      server.wsUri.toString(),
      headers: {'Authorization': 'Bearer ${server.token}'},
    );
    final client = _TestClient(socket);
    addTearDown(client.close);

    final result = await client.request(HostMethods.agentsList, {});
    final agents = decodeAgentInfos(result);
    final fake = agents.singleWhere((agent) => agent.id == 'fake');
    expect(fake.available, isTrue);
    expect(fake.executable, isNull);
  });

  test('maps method errors to port errors', () async {
    final socket = await WebSocket.connect(
      server.wsUri.toString(),
      headers: {'Authorization': 'Bearer ${server.token}'},
    );
    final client = _TestClient(socket);
    addTearDown(client.close);

    await expectLater(
      client.request('sessions.nope', {}),
      throwsA(
        isA<PortError>().having(
          (error) => error.code,
          'code',
          'unknown_method',
        ),
      ),
    );

    await expectLater(
      client.request(HostMethods.sessionsOpen, <String, Object?>{}),
      throwsA(
        isA<PortError>().having(
          (error) => error.code,
          'code',
          'invalid_params',
        ),
      ),
    );

    await expectLater(
      client.request(
        HostMethods.sessionsOpen,
        const SessionIdParams(sessionId: 'missing').toJson(),
      ),
      throwsA(
        isA<PortError>().having((error) => error.code, 'code', 'not_found'),
      ),
    );
  });

  test('manages routines over WebSocket', () async {
    final socket = await WebSocket.connect(
      server.wsUri.toString(),
      headers: {'Authorization': 'Bearer ${server.token}'},
    );
    final client = _TestClient(socket);
    addTearDown(client.close);

    final createdRaw = await client.request(
      HostMethods.routinesCreate,
      const RoutineCreateParams(
        name: '巡检',
        prompt: '检查仓库',
        schedule: RoutineSchedule.every(minutes: 5),
        agentId: 'fake',
        enabled: false,
      ).toJson(),
    );
    final routine = Routine.fromJson(
      jsonValueMap(createdRaw, r'$.routinesCreate'),
    );
    expect(routine.name, '巡检');
    expect(routine.enabled, isFalse);

    final listed = await client.request(HostMethods.routinesList, const {});
    final routines = [
      for (final item in jsonValueList(listed, r'$'))
        Routine.fromJson(jsonValueMap(item, r'$[]')),
    ];
    expect(routines.single.id, routine.id);

    final updatedRaw = await client.request(
      HostMethods.routinesUpdate,
      RoutineUpdateParams(id: routine.id, enabled: true).toJson(),
    );
    final updated = Routine.fromJson(
      jsonValueMap(updatedRaw, r'$.routinesUpdate'),
    );
    expect(updated.enabled, isTrue);
    expect(updated.nextRunAt, isNotNull);

    final runRaw = await client.request(
      HostMethods.routinesRun,
      RoutineIdParams(id: routine.id).toJson(),
    );
    final summary = SessionSummary.fromJson(
      jsonValueMap(runRaw, r'$.routinesRun'),
    );
    expect(summary.title, '巡检');

    await client.request(
      HostMethods.routinesDelete,
      RoutineIdParams(id: routine.id).toJson(),
    );
    final after = await client.request(HostMethods.routinesList, const {});
    expect(jsonValueList(after, r'$'), isEmpty);
  });

  test('serves published artifacts over HTTP', () async {
    final socket = await WebSocket.connect(
      server.wsUri.toString(),
      headers: {'Authorization': 'Bearer ${server.token}'},
    );
    final client = _TestClient(socket);
    addTearDown(client.close);

    final createdRaw = await client.request(
      HostMethods.artifactsCreate,
      const ArtifactCreateParams(
        title: '发布测试',
        kind: ArtifactKind.slides,
        content: {
          'slides': [
            {
              'title': '第一页',
              'bullets': ['hello'],
            },
          ],
        },
      ).toJson(),
    );
    final artifact = Artifact.fromJson(
      jsonValueMap(createdRaw, r'$.artifactsCreate'),
    );

    final exportRaw = await client.request(
      HostMethods.artifactsExport,
      ArtifactExportParams(id: artifact.id, format: 'pptx').toJson(),
    );
    final export = ArtifactExportResult.fromJson(
      jsonValueMap(exportRaw, r'$.artifactsExport'),
    );
    expect(export.format, 'pptx');
    expect(await File(export.path).exists(), isTrue);

    final publishRaw = await client.request(
      HostMethods.artifactsPublish,
      ArtifactPublishParams(id: artifact.id).toJson(),
    );
    final published = ArtifactPublishResult.fromJson(
      jsonValueMap(publishRaw, r'$.artifactsPublish'),
    );
    expect(published.url, startsWith('http://127.0.0.1:'));
    expect(published.url, endsWith('/p/${artifact.id}'));

    final httpClient = HttpClient();
    addTearDown(httpClient.close);
    final response = await (await httpClient.getUrl(Uri.parse(published.url)))
        .close();
    expect(response.statusCode, 200);
    final body = await response.transform(utf8.decoder).join();
    expect(body, contains('<h1>第一页</h1>'));

    await client.request(
      HostMethods.artifactsUnpublish,
      ArtifactIdParams(id: artifact.id).toJson(),
    );
    final missing = await (await httpClient.getUrl(Uri.parse(published.url)))
        .close();
    expect(missing.statusCode, 404);
    await missing.drain<void>();
  });

  test(
    'marketplace plugin takes effect for sessions through the daemon',
    () async {
      final temp = await Directory.systemTemp.createTemp('athena-ext-daemon-');
      addTearDown(() => temp.delete(recursive: true));
      final defaultServer = await DaemonServer.start(
        token: 'ext-token',
        routineStorePath: '${temp.path}/routines.json',
        workflowStorePath: '${temp.path}/workflows.json',
        artifactStorePath: '${temp.path}/artifacts.json',
        artifactExportDir: '${temp.path}/exports',
        artifactPublishedDir: '${temp.path}/published',
        extensionsDir: '${temp.path}/extensions',
      );
      addTearDown(defaultServer.close);

      final socket = await WebSocket.connect(
        defaultServer.wsUri.toString(),
        headers: {'Authorization': 'Bearer ${defaultServer.token}'},
      );
      final client = _TestClient(socket);
      addTearDown(client.close);

      await client.request(
        HostMethods.marketplaceInstall,
        const MarketplaceInstallParams(id: 'chinese-helper').toJson(),
      );
      final pluginsRaw = await client.request(
        HostMethods.pluginsList,
        const {},
      );
      final plugins = [
        for (final item in jsonValueList(pluginsRaw, r'$'))
          PluginInfo.fromJson(jsonValueMap(item, r'$[]')),
      ];
      expect(plugins.single.id, 'chinese-helper');
      expect(plugins.single.enabled, isTrue);

      late SessionSummary created;
      await _waitForTurnDone(client, () async {
        final raw = await client.request(
          HostMethods.sessionsCreate,
          const SessionsCreateParams(
            agentId: 'fake',
            projectPath: null,
            prompt: [TextUserContent(text: 'plugin check')],
          ).toJson(),
        );
        created = SessionSummary.fromJson(jsonValueMap(raw, r'$.create'));
      });
      final snapshotRaw = await client.request(
        HostMethods.sessionsOpen,
        SessionIdParams(sessionId: created.id).toJson(),
      );
      final snapshot = SessionSnapshot.fromJson(
        jsonValueMap(snapshotRaw, r'$.open'),
      );
      final reply = snapshot.entries.whereType<AgentEntry>().single;
      expect(reply.markdown, contains('中文回答'));
      expect(reply.markdown, contains('plugin check'));
    },
  );

  test('discovers and removes the daemon endpoint file', () async {
    final directory = await Directory.systemTemp.createTemp('athena-test-');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/daemon.json';

    expect(await DaemonDiscovery.read(path: path), isNull);

    const endpoint = DaemonEndpoint(
      host: '127.0.0.1',
      port: 4567,
      token: 'secret',
      pid: 4242,
    );
    await DaemonDiscovery.write(endpoint, path: path);
    final read = await DaemonDiscovery.read(path: path);
    expect(read?.toJson(), endpoint.toJson());

    await DaemonDiscovery.remove(path: path, pid: 1);
    expect(await DaemonDiscovery.read(path: path), isNotNull);

    await DaemonDiscovery.remove(path: path, pid: 4242);
    expect(await DaemonDiscovery.read(path: path), isNull);
  });
}
