import 'dart:async';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

String _fixturePath() =>
    '${Directory.current.path}/test/fixtures/fake_claude.dart';

ClaudeDriver _claudeDriver() => ClaudeDriver(
  executable: findExecutable('dart') ?? 'dart',
  launchPrefix: [_fixturePath()],
);

Future<Directory> _tempDir() async {
  final directory = await Directory.systemTemp.createTemp(
    'athena-claude-test-',
  );
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

void main() {
  test('maps a stream-json turn into driver events', () async {
    final directory = await _tempDir();
    final session = await _claudeDriver().start(cwd: directory.path);
    addTearDown(session.dispose);

    final events = await session
        .runTurn(
          const AgentTurnInput(
            text: 'hello',
            content: [TextUserContent(text: 'hello')],
          ),
        )
        .toList()
        .timeout(const Duration(seconds: 5));

    expect(session.agentSessionId, 'claude-session-1');

    final thought = events.whereType<DriverThoughtDelta>().single;
    expect(thought.text, '想一下。');

    final toolStart = events.whereType<DriverToolStarted>().single;
    expect(toolStart.id, 'toolu_1');
    expect(toolStart.title, 'Bash');
    expect(toolStart.toolKind, ToolKind.execute);
    expect(toolStart.rawInput, contains('echo hi'));

    final toolEnd = events.whereType<DriverToolUpdated>().single;
    expect(toolEnd.id, 'toolu_1');
    expect(toolEnd.status, ToolStatus.completed);
    expect((toolEnd.content!.single as MarkdownToolContent).markdown, 'hi\n');

    final text = events
        .whereType<DriverTextDelta>()
        .map((event) => event.text)
        .join();
    expect(text, '你好，Claude 回复：hello');

    final usage = events.whereType<DriverUsage>().single.usage;
    expect(usage.costUsd, closeTo(0.0123, 0.00001));
    expect(usage.models.single.model, 'claude-sonnet-4-5');
    expect(usage.models.single.input, 100);
    expect(usage.models.single.output, 20);

    expect((events.last as DriverTurnEnded).stopReason, StopReason.endTurn);
  });

  test('runs multiple turns on the same process', () async {
    final directory = await _tempDir();
    final session = await _claudeDriver().start(cwd: directory.path);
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

    expect(await ask('one'), contains('Claude 回复：one'));
    expect(await ask('two'), contains('Claude 回复：two'));
  });

  test('cancel kills the process and the next turn resumes', () async {
    final directory = await _tempDir();
    final session = await _claudeDriver().start(cwd: directory.path);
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
    expect(events.last, isA<DriverTurnEnded>());
    expect((events.last as DriverTurnEnded).stopReason, StopReason.cancelled);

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
    expect(text, contains('Claude 回复：again'));
    expect(session.agentSessionId, 'claude-session-1');
  });

  test('agent host maps Claude events into thread entries', () async {
    final directory = await _tempDir();
    final host = AgentHost(drivers: {'claude-code': _claudeDriver()});
    addTearDown(host.close);

    final summary = await host.createSession(
      SessionsCreateParams(agentId: 'claude-code', projectPath: directory.path),
    );
    expect(summary.status, SessionStatus.ready);

    final done = Completer<void>();
    final subscription = host.events.listen((event) {
      if (!done.isCompleted &&
          event is SessionSummaryEvent &&
          event.summary.id == summary.id &&
          event.summary.status == SessionStatus.ready &&
          event.summary.title == 'hello claude') {
        done.complete();
      }
    });
    addTearDown(subscription.cancel);

    await host.prompt(summary.id, const [
      TextUserContent(text: 'hello claude'),
    ]);
    await done.future.timeout(const Duration(seconds: 5));

    final snapshot = host.openSession(summary.id);
    expect(snapshot.entries.map((entry) => entry.kind).toList(), [
      'user',
      'thought',
      'agent',
      'tool',
      'turn_end',
    ]);
    final agent = snapshot.entries[2] as AgentEntry;
    expect(agent.markdown, contains('你好，'));
    expect(agent.markdown, contains('Claude 回复：hello claude'));
    expect(snapshot.session.acpSessionId, 'claude-session-1');
  });

  test('permission requests wait for the user answer', () async {
    final directory = await _tempDir();
    final session = await _claudeDriver().start(cwd: directory.path);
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
            expect(event.title, 'Bash');
            expect(event.toolId, 'toolu_1');
            expect(event.rawInput, contains('rm -rf'));
            expect(event.options.map((option) => option.kind), [
              PermissionKind.allowOnce,
              PermissionKind.rejectOnce,
            ]);
            unawaited(
              session.respondPermission(
                event.requestId,
                const PermissionAnswer(optionId: 'allow'),
              ),
            );
          }
          return event;
        })
        .toList()
        .timeout(const Duration(seconds: 5));

    expect(events.whereType<DriverPermissionRequested>(), hasLength(1));
    final tool = events.whereType<DriverToolUpdated>().single;
    expect(tool.status, ToolStatus.completed);
    final text = events
        .whereType<DriverTextDelta>()
        .map((event) => event.text)
        .join();
    expect(text, contains('（行为=allow）'));
    expect((events.last as DriverTurnEnded).stopReason, StopReason.endTurn);
  });

  test('AskUserQuestion turns into structured questions', () async {
    final directory = await _tempDir();
    final session = await _claudeDriver().start(cwd: directory.path);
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
            expect(event.questions, hasLength(1));
            expect(event.questions!.single.question, '继续吗？');
            expect(
              event.questions!.single.options.map((option) => option.label),
              ['是', '否'],
            );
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
}
