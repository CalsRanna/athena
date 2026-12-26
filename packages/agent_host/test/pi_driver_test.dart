import 'dart:async';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

String _fixturePath() => '${Directory.current.path}/test/fixtures/fake_pi.dart';

PiDriver _piDriver() => PiDriver(
  executable: findExecutable('dart') ?? 'dart',
  launchPrefix: [_fixturePath()],
);

Future<Directory> _tempDir() async {
  final directory = await Directory.systemTemp.createTemp('athena-pi-test-');
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

void main() {
  test('starts a session and maps a turn into driver events', () async {
    final directory = await _tempDir();
    final session = await _piDriver().start(cwd: directory.path);
    addTearDown(session.dispose);

    expect(session.agentSessionId, 'pi-session-1');

    final events = await session
        .runTurn(
          const AgentTurnInput(
            text: 'hello',
            content: [TextUserContent(text: 'hello')],
          ),
        )
        .toList()
        .timeout(const Duration(seconds: 5));

    expect(events.first, isA<DriverThoughtDelta>());
    expect((events.first as DriverThoughtDelta).text, '想一下。');

    final toolStart = events.whereType<DriverToolStarted>().single;
    expect(toolStart.id, 'call-1');
    expect(toolStart.title, 'bash');
    expect(toolStart.toolKind, ToolKind.execute);
    expect(toolStart.rawInput, contains('echo hi'));

    final toolEnd = events.whereType<DriverToolUpdated>().single;
    expect(toolEnd.id, 'call-1');
    expect(toolEnd.status, ToolStatus.completed);
    expect((toolEnd.content!.single as MarkdownToolContent).markdown, 'hi\n');

    final text = events
        .whereType<DriverTextDelta>()
        .map((event) => event.text)
        .join();
    expect(text, '你好，Pi 回复：hello');

    final ended = events.last as DriverTurnEnded;
    expect(ended.stopReason, StopReason.endTurn);
  });

  test('cancel aborts the running turn', () async {
    final directory = await _tempDir();
    final session = await _piDriver().start(cwd: directory.path);
    addTearDown(session.dispose);

    final eventsFuture = session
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
    final events = await eventsFuture;

    expect(events.last, isA<DriverTurnEnded>());
    expect((events.last as DriverTurnEnded).stopReason, StopReason.cancelled);
    expect(events.whereType<DriverToolStarted>(), isEmpty);
  });

  test('runs multiple turns on the same session process', () async {
    final directory = await _tempDir();
    final session = await _piDriver().start(cwd: directory.path);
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

    expect(await ask('one'), contains('Pi 回复：one'));
    expect(await ask('two'), contains('Pi 回复：two'));
  });

  test('agent host maps Pi events into thread entries', () async {
    final directory = await _tempDir();
    final host = AgentHost(drivers: {'pi': _piDriver()});
    addTearDown(host.close);

    final agents = host.listAgents();
    expect(agents.singleWhere((agent) => agent.id == 'pi').name, 'Pi');

    final summary = await host.createSession(
      SessionsCreateParams(agentId: 'pi', projectPath: directory.path),
    );
    expect(summary.status, SessionStatus.ready);
    expect(summary.agentId, 'pi');

    final done = Completer<void>();
    final subscription = host.events.listen((event) {
      if (!done.isCompleted &&
          event is SessionSummaryEvent &&
          event.summary.id == summary.id &&
          event.summary.status == SessionStatus.ready &&
          event.summary.title == 'hello pi') {
        done.complete();
      }
    });
    addTearDown(subscription.cancel);

    await host.prompt(summary.id, const [TextUserContent(text: 'hello pi')]);
    await done.future.timeout(const Duration(seconds: 5));

    final snapshot = host.openSession(summary.id);
    expect(snapshot.entries.map((entry) => entry.kind).toList(), [
      'user',
      'thought',
      'tool',
      'agent',
      'turn_end',
    ]);
    expect(snapshot.session.status, SessionStatus.ready);
    final agent = snapshot.entries[3] as AgentEntry;
    expect(agent.markdown, contains('Pi 回复：hello pi'));
    final tool = snapshot.entries[2] as ToolEntry;
    expect(tool.status, ToolStatus.completed);
    expect(tool.toolKind, ToolKind.execute);
  });
}
