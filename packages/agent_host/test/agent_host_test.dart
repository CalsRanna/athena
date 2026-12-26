import 'dart:async';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:athena_fake_agent/athena_fake_agent.dart';
import 'package:test/test.dart';

Future<void> _waitForTurnEnd(
  Stream<HostEvent> events,
  Future<void> Function() trigger,
  List<HostEvent> sink,
) async {
  final done = Completer<void>();
  var sawTurnEnd = false;
  final subscription = events.listen((event) {
    sink.add(event);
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
  await trigger();
  try {
    await done.future.timeout(const Duration(seconds: 2));
  } finally {
    await subscription.cancel();
  }
}

AgentHost _fakeHost({Duration delay = Duration.zero}) => AgentHost(
  drivers: {'fake': FakeAgentDriver(agent: FakeAgent(chunkDelay: delay))},
);

class _FailingDriver implements AgentDriver {
  @override
  String get id => 'broken';

  @override
  String get name => 'Broken Agent';

  @override
  String? get executable => null;

  @override
  bool get isAvailable => true;

  @override
  Future<AgentSession> start({
    required String cwd,
    Map<String, String>? environment,
  }) async => throw StateError('spawn failed');
}

class _ProbeDriver implements AgentDriver {
  Map<String, String>? lastEnvironment;
  String? lastText;

  @override
  String get id => 'probe';

  @override
  String get name => 'Probe Agent';

  @override
  String? get executable => null;

  @override
  bool get isAvailable => true;

  @override
  Future<AgentSession> start({
    required String cwd,
    Map<String, String>? environment,
  }) async {
    lastEnvironment = environment;
    return _ProbeSession(this);
  }
}

class _ProbeSession implements AgentSession {
  _ProbeSession(this.driver);

  final _ProbeDriver driver;

  @override
  String? get agentSessionId => 'probe-session';

  @override
  Stream<DriverEvent> runTurn(AgentTurnInput input) async* {
    driver.lastText = input.text;
    yield const DriverTextDelta('probe reply');
    yield const DriverTurnEnded();
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<void> respondPermission(
    String requestId,
    PermissionAnswer answer,
  ) async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  late AgentHost host;

  setUp(() {
    host = _fakeHost();
  });

  tearDown(() => host.close());

  test('create with prompt streams entries and patches to turn end', () async {
    final events = <HostEvent>[];
    late SessionSummary summary;
    await _waitForTurnEnd(host.events, () async {
      summary = await host.createSession(
        const SessionsCreateParams(
          agentId: 'fake',
          projectPath: null,
          prompt: [TextUserContent(text: 'hello world')],
        ),
      );
    }, events);

    final snapshot = host.openSession(summary.id);
    expect(snapshot.entries.map((entry) => entry.kind).toList(), [
      'user',
      'thought',
      'tool',
      'agent',
      'turn_end',
    ]);

    final user = snapshot.entries[0] as UserEntry;
    expect((user.content.single as TextUserContent).text, 'hello world');

    final thought = snapshot.entries[1] as ThoughtEntry;
    expect(thought.markdown, '先想一下怎么回答。');
    expect(thought.streaming, isFalse);
    expect(thought.durationMs, isNotNull);

    final tool = snapshot.entries[2] as ToolEntry;
    expect(tool.toolKind, ToolKind.execute);
    expect(tool.status, ToolStatus.completed);
    expect(tool.rawInput, 'hello world');
    expect((tool.content.single as MarkdownToolContent).markdown, 'echo: ok');

    final agent = snapshot.entries[3] as AgentEntry;
    expect(agent.markdown, contains('hello world'));
    expect(agent.streaming, isFalse);

    final turnEnd = snapshot.entries[4] as TurnEndEntry;
    expect(turnEnd.stopReason, StopReason.endTurn);
    expect(turnEnd.durationMs, greaterThanOrEqualTo(0));

    expect(snapshot.session.status, SessionStatus.ready);
    expect(snapshot.session.title, 'hello world');
    expect(snapshot.session.turnStartedAt, isNull);
    expect(summary.scratch, isTrue);
    expect(summary.projectPath, isNot(isEmpty));
    expect(snapshot.epoch, host.epoch);

    final patchBatches = events
        .whereType<SessionPatchesEvent>()
        .map((event) => event.batch)
        .toList();
    expect(patchBatches, isNotEmpty);
    expect(patchBatches.last.seq, snapshot.seq);
    for (var i = 0; i < patchBatches.length; i++) {
      expect(patchBatches[i].sessionId, summary.id);
      expect(patchBatches[i].seq, i + 1);
    }

    final ops = [
      for (final batch in patchBatches)
        for (final patch in batch.patches) patch.toJson()['op'],
    ];
    expect(ops, containsAll(['entry.add', 'entry.appendText', 'entry.update']));

    final summaryStatuses = events
        .whereType<SessionSummaryEvent>()
        .map((event) => event.summary.status)
        .toList();
    expect(
      summaryStatuses,
      containsAllInOrder([
        SessionStatus.starting,
        SessionStatus.ready,
        SessionStatus.running,
        SessionStatus.ready,
      ]),
    );
  });

  test('prompt after create adds a user entry and runs a turn', () async {
    final summary = await host.createSession(
      const SessionsCreateParams(
        agentId: 'fake',
        projectPath: '/tmp/project',
        title: 'Explicit title',
      ),
    );
    expect(summary.status, SessionStatus.ready);
    expect(summary.scratch, isFalse);
    expect(summary.title, 'Explicit title');

    final events = <HostEvent>[];
    await _waitForTurnEnd(host.events, () async {
      await host.prompt(summary.id, const [TextUserContent(text: 'again')]);
    }, events);

    final snapshot = host.openSession(summary.id);
    expect(snapshot.entries.first, isA<UserEntry>());
    expect(snapshot.entries.last, isA<TurnEndEntry>());
    expect(snapshot.session.title, 'Explicit title');
  });

  test('queues a prompt sent while a turn is running', () async {
    final slowHost = _fakeHost(delay: const Duration(milliseconds: 15));
    addTearDown(slowHost.close);

    final done = Completer<void>();
    var turnEnds = 0;
    final subscription = slowHost.events.listen((event) {
      if (event is SessionPatchesEvent &&
          event.batch.patches.any(
            (patch) => patch is EntryAddPatch && patch.entry is TurnEndEntry,
          )) {
        turnEnds += 1;
      }
      if (turnEnds == 2 &&
          event is SessionSummaryEvent &&
          event.summary.status == SessionStatus.ready &&
          !done.isCompleted) {
        done.complete();
      }
    });
    addTearDown(subscription.cancel);

    final summary = await slowHost.createSession(
      const SessionsCreateParams(agentId: 'fake', projectPath: '/tmp/project'),
    );
    await slowHost.prompt(summary.id, const [TextUserContent(text: 'first')]);
    expect(
      slowHost.openSession(summary.id).session.status,
      SessionStatus.running,
    );

    // 回合进行中发送的消息会立即进入线程并标记为插话。
    await slowHost.prompt(summary.id, const [TextUserContent(text: 'second')]);
    final queued = slowHost.openSession(summary.id);
    expect(queued.session.status, SessionStatus.running);
    final steered = queued.entries.whereType<UserEntry>().last;
    expect(steered.steered, isTrue);
    expect((steered.content.single as TextUserContent).text, 'second');

    await done.future.timeout(const Duration(seconds: 2));
    final snapshot = slowHost.openSession(summary.id);
    expect(snapshot.session.status, SessionStatus.ready);
    final users = snapshot.entries.whereType<UserEntry>().toList();
    expect(users, hasLength(2));
    expect(users.last.steered, isTrue);
    expect(snapshot.entries.whereType<TurnEndEntry>(), hasLength(2));
    expect(
      snapshot.entries.whereType<AgentEntry>().last.markdown,
      contains('second'),
    );
  });

  test('forks a session with its thread history', () async {
    final events = <HostEvent>[];
    late SessionSummary source;
    await _waitForTurnEnd(host.events, () async {
      source = await host.createSession(
        const SessionsCreateParams(
          agentId: 'fake',
          projectPath: null,
          prompt: [TextUserContent(text: 'original')],
        ),
      );
    }, events);
    final original = host.openSession(source.id);

    final forked = await host.forkSession(
      SessionsForkParams(sessionId: source.id),
    );
    expect(forked.id, isNot(source.id));
    expect(forked.parentId, source.id);
    expect(forked.title, original.session.title);
    expect(forked.status, SessionStatus.ready);

    final forkedSnapshot = host.openSession(forked.id);
    expect(
      forkedSnapshot.entries.map((entry) => entry.kind).toList(),
      original.entries.map((entry) => entry.kind).toList(),
    );
    expect(
      (forkedSnapshot.entries.first as UserEntry).content.single,
      isA<TextUserContent>().having((item) => item.text, 'text', 'original'),
    );

    // 分叉出来的会话可以继续对话，且不影响原会话。
    await _waitForTurnEnd(host.events, () async {
      await host.prompt(forked.id, const [TextUserContent(text: 'branch')]);
    }, events);
    expect(
      host
          .openSession(forked.id)
          .entries
          .whereType<UserEntry>()
          .last
          .content
          .single,
      isA<TextUserContent>().having((item) => item.text, 'text', 'branch'),
    );
    expect(
      host.openSession(source.id).entries.whereType<UserEntry>(),
      hasLength(1),
    );
  });

  test('hands off a session to another agent with its history', () async {
    final handoffHost = AgentHost(
      drivers: {
        'fake': const FakeAgentDriver(),
        'other': const FakeAgentDriver(),
      },
    );
    addTearDown(handoffHost.close);

    final events = <HostEvent>[];
    late SessionSummary source;
    await _waitForTurnEnd(handoffHost.events, () async {
      source = await handoffHost.createSession(
        const SessionsCreateParams(
          agentId: 'fake',
          projectPath: null,
          prompt: [TextUserContent(text: 'handover')],
        ),
      );
    }, events);
    final original = handoffHost.openSession(source.id);

    await expectLater(
      handoffHost.handoffSession(
        SessionsHandoffParams(sessionId: source.id, agentId: 'fake'),
      ),
      throwsA(
        isA<HostException>().having(
          (error) => error.code,
          'code',
          PortErrorCode.invalidParams,
        ),
      ),
    );

    final handed = await handoffHost.handoffSession(
      SessionsHandoffParams(sessionId: source.id, agentId: 'other'),
    );
    expect(handed.id, isNot(source.id));
    expect(handed.agentId, 'other');
    expect(handed.parentId, source.id);
    expect(handed.title, original.session.title);
    expect(
      handoffHost
          .openSession(handed.id)
          .entries
          .map((entry) => entry.kind)
          .toList(),
      original.entries.map((entry) => entry.kind).toList(),
    );
  });

  test('summarizes usage and cost from completed turns', () async {
    final events = <HostEvent>[];
    await _waitForTurnEnd(host.events, () async {
      await host.createSession(
        const SessionsCreateParams(
          agentId: 'fake',
          projectPath: null,
          prompt: [TextUserContent(text: 'hello world')],
        ),
      );
    }, events);

    final usage = host.usageSummary();
    expect(usage.sessionCount, 1);
    expect(usage.turnCount, 1);
    expect(usage.toolCount, 1);
    expect(usage.inputTokens, 'hello world'.length);
    expect(usage.outputTokens, greaterThan(0));
    expect(usage.cacheReadTokens, 0);
    expect(usage.costUsd, 0);
    expect(usage.models.single.model, 'fake-model');
    expect(usage.models.single.inputTokens, 'hello world'.length);
  });

  test(
    'injects plugin instructions and environment into every agent',
    () async {
      final probe = _ProbeDriver();
      var instructions = ['PLUGIN_RULE: answer briefly'];
      var environment = {'ATHENA_PLUGIN_TEST': '1'};
      final pluginHost = AgentHost(
        drivers: {
          'fake': FakeAgentDriver(
            agent: const FakeAgent(chunkDelay: Duration.zero),
          ),
          'probe': probe,
        },
        instructionsProvider: () => instructions,
        environmentProvider: () => environment,
      );
      addTearDown(pluginHost.close);

      final fakeEvents = <HostEvent>[];
      late SessionSummary fakeSummary;
      await _waitForTurnEnd(pluginHost.events, () async {
        fakeSummary = await pluginHost.createSession(
          const SessionsCreateParams(
            agentId: 'fake',
            projectPath: null,
            prompt: [TextUserContent(text: 'hello')],
          ),
        );
      }, fakeEvents);
      final fakeReply = pluginHost
          .openSession(fakeSummary.id)
          .entries
          .whereType<AgentEntry>()
          .single;
      expect(fakeReply.markdown, contains('PLUGIN_RULE'));
      expect(fakeReply.markdown, contains('hello'));

      final probeEvents = <HostEvent>[];
      late SessionSummary probeSummary;
      await _waitForTurnEnd(pluginHost.events, () async {
        probeSummary = await pluginHost.createSession(
          const SessionsCreateParams(
            agentId: 'probe',
            projectPath: null,
            prompt: [TextUserContent(text: 'probe question')],
          ),
        );
      }, probeEvents);
      expect(probe.lastEnvironment?['ATHENA_PLUGIN_TEST'], '1');
      expect(probe.lastText, contains('PLUGIN_RULE'));
      expect(probe.lastText, contains('probe question'));
      final visibleUser = pluginHost
          .openSession(probeSummary.id)
          .entries
          .whereType<UserEntry>()
          .single;
      expect(
        (visibleUser.content.single as TextUserContent).text,
        'probe question',
      );

      instructions = [];
      environment = {};
      final offEvents = <HostEvent>[];
      await _waitForTurnEnd(pluginHost.events, () async {
        await pluginHost.createSession(
          const SessionsCreateParams(
            agentId: 'probe',
            projectPath: null,
            prompt: [TextUserContent(text: 'later')],
          ),
        );
      }, offEvents);
      expect(probe.lastEnvironment, isNull);
      expect(probe.lastText, 'later');
    },
  );

  test('attaches a subagent entry to the parent session', () async {
    final parent = await host.createSession(
      const SessionsCreateParams(agentId: 'fake', projectPath: '/tmp/project'),
    );
    final child = await host.createSession(
      SessionsCreateParams(
        agentId: 'fake',
        projectPath: '/tmp/project',
        parentId: parent.id,
      ),
    );

    final entry = host
        .openSession(parent.id)
        .entries
        .whereType<SubagentEntry>()
        .single;
    expect(entry.sessionId, child.id);
  });

  test('reports a failed driver start and keeps the session usable', () async {
    final failingHost = AgentHost(drivers: {'broken': _FailingDriver()});
    addTearDown(failingHost.close);

    final summary = await failingHost.createSession(
      const SessionsCreateParams(agentId: 'broken', projectPath: null),
    );
    expect(summary.status, SessionStatus.failed);
    expect(summary.error, contains('spawn failed'));

    await expectLater(
      failingHost.prompt(summary.id, const [TextUserContent(text: 'hi')]),
      throwsA(
        isA<HostException>().having(
          (error) => error.code,
          'code',
          PortErrorCode.agentUnavailable,
        ),
      ),
    );
  });

  test('rejects unknown agents', () async {
    await expectLater(
      host.createSession(
        const SessionsCreateParams(agentId: 'nope', projectPath: null),
      ),
      throwsA(
        isA<HostException>().having(
          (error) => error.code,
          'code',
          PortErrorCode.invalidParams,
        ),
      ),
    );
  });

  test('lists registered agents with availability', () {
    final agents = host.listAgents();
    final fake = agents.singleWhere((agent) => agent.id == 'fake');
    expect(fake.available, isTrue);
    expect(fake.executable, isNull);
  });

  test('throws notFound for unknown sessions', () async {
    expect(
      () => host.openSession('missing'),
      throwsA(
        isA<HostException>().having(
          (error) => error.code,
          'code',
          PortErrorCode.notFound,
        ),
      ),
    );
    expect(() => host.cancel('missing'), throwsA(isA<HostException>()));
    expect(() => host.watch('missing'), throwsA(isA<HostException>()));
    await expectLater(
      host.prompt('missing', const [TextUserContent(text: 'hi')]),
      throwsA(isA<HostException>()),
    );
  });

  test('lists and filters sessions', () async {
    final first = await host.createSession(
      const SessionsCreateParams(agentId: 'fake', projectPath: '/repo/a'),
    );
    final second = await host.createSession(
      const SessionsCreateParams(agentId: 'fake', projectPath: null),
    );
    expect(host.listSessions(), hasLength(2));
    expect(host.listSessions(projectPath: '/repo/a').single.id, first.id);
    expect(host.listSessions(excludeArchived: true), hasLength(2));
    expect(host.listSessions().map((s) => s.id), contains(second.id));
  });

  test('snapshot from an index returns the remaining entries', () async {
    final summary = await host.createSession(
      const SessionsCreateParams(
        agentId: 'fake',
        projectPath: null,
        prompt: [TextUserContent(text: 'hi')],
      ),
    );
    final completer = Completer<void>();
    final subscription = host.events.listen((event) {
      if (!completer.isCompleted &&
          event is SessionSummaryEvent &&
          event.summary.id == summary.id &&
          event.summary.status == SessionStatus.ready &&
          event.summary.title == 'hi') {
        completer.complete();
      }
    });
    addTearDown(subscription.cancel);
    await completer.future.timeout(const Duration(seconds: 2));

    final full = host.openSession(summary.id);
    final sliced = host.snapshot(summary.id, from: 2);
    expect(sliced.entries, hasLength(full.entries.length - 2));
    expect(sliced.entries.first.id, full.entries[2].id);
  });
}
