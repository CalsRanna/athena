import 'dart:async';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:athena_fake_agent/athena_fake_agent.dart';
import 'package:test/test.dart';

Future<void> _waitForTurnEnd(
  Stream<HostEvent> events,
  void Function() trigger,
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
  trigger();
  try {
    await done.future.timeout(const Duration(seconds: 2));
  } finally {
    await subscription.cancel();
  }
}

void main() {
  late AgentHost host;

  setUp(() {
    host = AgentHost(fakeAgent: const FakeAgent(chunkDelay: Duration.zero));
  });

  tearDown(() => host.close());

  test('create with prompt streams entries and patches to turn end', () async {
    final events = <HostEvent>[];
    late SessionSummary summary;
    await _waitForTurnEnd(host.events, () {
      summary = host.createSession(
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
        SessionStatus.ready,
        SessionStatus.running,
        SessionStatus.ready,
      ]),
    );
  });

  test('prompt after create adds a user entry and runs a turn', () async {
    final summary = host.createSession(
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
    await _waitForTurnEnd(
      host.events,
      () => host.prompt(summary.id, const [TextUserContent(text: 'again')]),
      events,
    );

    final snapshot = host.openSession(summary.id);
    expect(snapshot.entries.first, isA<UserEntry>());
    expect(snapshot.entries.last, isA<TurnEndEntry>());
    expect(snapshot.session.title, 'Explicit title');
  });

  test('rejects a second prompt while a turn is running', () async {
    final slowHost = AgentHost(
      fakeAgent: const FakeAgent(chunkDelay: Duration(milliseconds: 15)),
    );
    addTearDown(slowHost.close);

    final summary = slowHost.createSession(
      const SessionsCreateParams(agentId: 'fake', projectPath: '/tmp/project'),
    );
    slowHost.prompt(summary.id, const [TextUserContent(text: 'first')]);
    expect(
      slowHost.openSession(summary.id).session.status,
      SessionStatus.running,
    );

    expect(
      () =>
          slowHost.prompt(summary.id, const [TextUserContent(text: 'second')]),
      throwsA(
        isA<HostException>().having(
          (error) => error.code,
          'code',
          PortErrorCode.busy,
        ),
      ),
    );

    slowHost.cancel(summary.id);
    final cancelled = slowHost.openSession(summary.id);
    expect(cancelled.session.status, SessionStatus.ready);
    expect(
      (cancelled.entries.last as TurnEndEntry).stopReason,
      StopReason.cancelled,
    );

    final countAfterCancel = cancelled.entries.length;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(
      slowHost.openSession(summary.id).entries,
      hasLength(countAfterCancel),
    );
  });

  test('throws notFound for unknown sessions', () {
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
  });

  test('lists and filters sessions', () {
    final first = host.createSession(
      const SessionsCreateParams(agentId: 'fake', projectPath: '/repo/a'),
    );
    final second = host.createSession(
      const SessionsCreateParams(agentId: 'fake', projectPath: null),
    );
    expect(host.listSessions(), hasLength(2));
    expect(host.listSessions(projectPath: '/repo/a').single.id, first.id);
    expect(host.listSessions(excludeArchived: true), hasLength(2));
    expect(host.listSessions().map((s) => s.id), contains(second.id));
  });

  test('snapshot from an index returns the remaining entries', () {
    final summary = host.createSession(
      const SessionsCreateParams(
        agentId: 'fake',
        projectPath: null,
        prompt: [TextUserContent(text: 'hi')],
      ),
    );
    // 等待首回合结束。
    final completer = Completer<void>();
    final subscription = host.events.listen((event) {
      if (!completer.isCompleted &&
          event is SessionSummaryEvent &&
          event.summary.id == summary.id &&
          event.summary.status == SessionStatus.ready) {
        completer.complete();
      }
    });
    addTearDown(subscription.cancel);
    return completer.future.then((_) {
      final full = host.openSession(summary.id);
      final sliced = host.snapshot(summary.id, from: 2);
      expect(sliced.entries, hasLength(full.entries.length - 2));
      expect(sliced.entries.first.id, full.entries[2].id);
    });
  });
}
