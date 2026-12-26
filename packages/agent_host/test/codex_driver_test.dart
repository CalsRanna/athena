import 'dart:async';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

String _fixturePath() =>
    '${Directory.current.path}/test/fixtures/fake_codex.dart';

CodexDriver _codexDriver() => CodexDriver(
  executable: findExecutable('dart') ?? 'dart',
  launchPrefix: [_fixturePath()],
);

Future<Directory> _tempDir() async {
  final directory = await Directory.systemTemp.createTemp('athena-codex-test-');
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

void main() {
  test('starts a thread and maps a turn into driver events', () async {
    final directory = await _tempDir();
    final session = await _codexDriver().start(cwd: directory.path);
    addTearDown(session.dispose);

    expect(session.agentSessionId, 'codex-thread-1');

    final events = await session
        .runTurn(
          const AgentTurnInput(
            text: 'hello',
            content: [TextUserContent(text: 'hello')],
          ),
        )
        .toList()
        .timeout(const Duration(seconds: 5));

    expect((events.first as DriverThoughtDelta).text, '想一下。');

    final starts = events.whereType<DriverToolStarted>().toList();
    expect(starts.map((event) => event.id), ['cmd-1', 'fc-1']);
    expect(starts[0].toolKind, ToolKind.execute);
    expect(starts[0].rawInput, 'echo hi');
    expect(starts[1].toolKind, ToolKind.edit);

    final updates = events.whereType<DriverToolUpdated>().toList();
    expect(updates.map((event) => event.id), ['cmd-1', 'fc-1']);
    expect(updates[0].status, ToolStatus.completed);
    expect(
      (updates[0].content!.single as MarkdownToolContent).markdown,
      'hi\n',
    );
    expect(
      (updates[1].content!.single as MarkdownToolContent).markdown,
      contains('a.txt'),
    );

    final text = events
        .whereType<DriverTextDelta>()
        .map((event) => event.text)
        .join();
    expect(text, '你好，Codex 回复：hello');

    expect((events.last as DriverTurnEnded).stopReason, StopReason.endTurn);
  });

  test('runs multiple turns on the same thread', () async {
    final directory = await _tempDir();
    final session = await _codexDriver().start(cwd: directory.path);
    addTearDown(session.dispose);

    Future<String> ask(String prompt) async {
      final events = await session
          .runTurn(
            AgentTurnInput(
              text: prompt,
              content: [TextUserContent(text: prompt)],
            ),
          )
          .toList()
          .timeout(const Duration(seconds: 5));
      return events
          .whereType<DriverTextDelta>()
          .map((event) => event.text)
          .join();
    }

    expect(await ask('one'), contains('Codex 回复：one'));
    expect(await ask('two'), contains('Codex 回复：two'));
  });

  test('cancel interrupts the turn', () async {
    final directory = await _tempDir();
    final session = await _codexDriver().start(cwd: directory.path);
    addTearDown(session.dispose);

    final slowEvents = session
        .runTurn(
          const AgentTurnInput(
            text: 'slow please',
            content: [TextUserContent(text: 'slow please')],
          ),
        )
        .toList()
        .timeout(const Duration(seconds: 5));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await session.cancel();
    final events = await slowEvents;

    expect((events.last as DriverTurnEnded).stopReason, StopReason.cancelled);
    expect(events.whereType<DriverToolStarted>(), isEmpty);

    final again = await session
        .runTurn(
          const AgentTurnInput(
            text: 'again',
            content: [TextUserContent(text: 'again')],
          ),
        )
        .toList()
        .timeout(const Duration(seconds: 5));
    final text = again
        .whereType<DriverTextDelta>()
        .map((event) => event.text)
        .join();
    expect(text, contains('Codex 回复：again'));
  });

  test('agent host maps Codex events into thread entries', () async {
    final directory = await _tempDir();
    final host = AgentHost(drivers: {'codex': _codexDriver()});
    addTearDown(host.close);

    final summary = await host.createSession(
      SessionsCreateParams(agentId: 'codex', projectPath: directory.path),
    );
    expect(summary.status, SessionStatus.ready);

    final done = Completer<void>();
    final subscription = host.events.listen((event) {
      if (!done.isCompleted &&
          event is SessionSummaryEvent &&
          event.summary.id == summary.id &&
          event.summary.status == SessionStatus.ready &&
          event.summary.title == 'hello codex') {
        done.complete();
      }
    });
    addTearDown(subscription.cancel);

    await host.prompt(summary.id, const [TextUserContent(text: 'hello codex')]);
    await done.future.timeout(const Duration(seconds: 5));

    final snapshot = host.openSession(summary.id);
    expect(snapshot.entries.map((entry) => entry.kind).toList(), [
      'user',
      'thought',
      'tool',
      'tool',
      'agent',
      'turn_end',
    ]);
    final agent = snapshot.entries[4] as AgentEntry;
    expect(agent.markdown, contains('Codex 回复：hello codex'));
    expect(snapshot.session.acpSessionId, 'codex-thread-1');
  });

  test('approval requests wait for the decision', () async {
    final directory = await _tempDir();
    final session = await _codexDriver().start(cwd: directory.path);
    addTearDown(session.dispose);

    final events = await session
        .runTurn(
          const AgentTurnInput(
            text: 'approve please',
            content: [TextUserContent(text: 'approve please')],
          ),
        )
        .map((event) {
          if (event is DriverPermissionRequested) {
            expect(event.toolId, 'cmd-1');
            expect(event.rawInput, 'rm -rf /tmp/x');
            expect(event.options.map((option) => option.id), [
              'accept',
              'decline',
            ]);
            unawaited(
              session.respondPermission(
                event.requestId,
                const PermissionAnswer(optionId: 'accept'),
              ),
            );
          }
          return event;
        })
        .toList()
        .timeout(const Duration(seconds: 5));

    expect(events.whereType<DriverPermissionRequested>(), hasLength(1));
    final text = events
        .whereType<DriverTextDelta>()
        .map((event) => event.text)
        .join();
    expect(text, contains('（审批=accept）'));
    expect((events.last as DriverTurnEnded).stopReason, StopReason.endTurn);
  });

  test('structured questions wait for the user answers', () async {
    final directory = await _tempDir();
    final session = await _codexDriver().start(cwd: directory.path);
    addTearDown(session.dispose);

    final events = await session
        .runTurn(
          const AgentTurnInput(
            text: 'ask please',
            content: [TextUserContent(text: 'ask please')],
          ),
        )
        .map((event) {
          if (event is DriverPermissionRequested) {
            final questions = event.questions;
            expect(questions, isNotNull);
            expect(questions, hasLength(1));
            expect(questions!.single.question, '继续吗？');
            expect(questions.single.options.map((option) => option.label), [
              '是',
              '否',
            ]);
            unawaited(
              session.respondPermission(
                event.requestId,
                const PermissionAnswer(
                  answers: [
                    QuestionAnswer(question: 0, choices: [0]),
                  ],
                ),
              ),
            );
          }
          return event;
        })
        .toList()
        .timeout(const Duration(seconds: 5));

    expect(events.whereType<DriverPermissionRequested>(), hasLength(1));
    final text = events
        .whereType<DriverTextDelta>()
        .map((event) => event.text)
        .join();
    expect(text, contains('（回答=是）'));
    expect((events.last as DriverTurnEnded).stopReason, StopReason.endTurn);
  });

  test('agent host routes structured question answers', () async {
    final directory = await _tempDir();
    final host = AgentHost(drivers: {'codex': _codexDriver()});
    addTearDown(host.close);

    final summary = await host.createSession(
      SessionsCreateParams(agentId: 'codex', projectPath: directory.path),
    );
    final done = Completer<void>();
    final subscription = host.events.listen((event) {
      if (!done.isCompleted &&
          event is SessionSummaryEvent &&
          event.summary.id == summary.id &&
          event.summary.status == SessionStatus.ready &&
          event.summary.title == 'ask please') {
        done.complete();
      }
    });
    addTearDown(subscription.cancel);

    await host.prompt(summary.id, const [TextUserContent(text: 'ask please')]);

    ToolEntry? pending;
    for (var attempt = 0; attempt < 200; attempt++) {
      for (final entry in host.openSession(summary.id).entries) {
        if (entry is ToolEntry &&
            entry.permission?.questions != null &&
            entry.permission!.questions!.isNotEmpty) {
          pending = entry;
          break;
        }
      }
      if (pending != null) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(pending, isNotNull);
    final permission = pending!.permission!;
    expect(permission.questions!.single.question, '继续吗？');

    await host.respondPermission(
      PermissionsRespondParams(
        sessionId: summary.id,
        requestId: permission.requestId,
        answers: const [
          QuestionAnswer(question: 0, choices: [0]),
        ],
      ),
    );
    await done.future.timeout(const Duration(seconds: 5));

    final snapshot = host.openSession(summary.id);
    final agent = snapshot.entries.whereType<AgentEntry>().single;
    expect(agent.markdown, contains('（回答=是）'));
    final tool = snapshot.entries.whereType<ToolEntry>().firstWhere(
      (entry) => entry.id == pending!.id,
    );
    expect(tool.permission, isNull);
    final result = tool.permissionResult;
    expect(result, isA<PermissionOptionResult>());
    final answered = (result! as PermissionOptionResult).questions;
    expect(answered, hasLength(1));
    expect(answered!.single.answer, '是');
  });
}
