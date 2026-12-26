import 'dart:async';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

String _fixturePath() =>
    '${Directory.current.path}/test/fixtures/fake_acp.dart';

AcpDriver _acpDriver() => AcpDriver(
  id: 'acp-test',
  name: 'ACP Test',
  executable: findExecutable('dart') ?? 'dart',
  launchPrefix: [_fixturePath()],
);

Future<Directory> _tempDir() async {
  final directory = await Directory.systemTemp.createTemp('athena-acp-test-');
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

void main() {
  test('starts a session and maps ACP updates into driver events', () async {
    final directory = await _tempDir();
    final session = await _acpDriver().start(cwd: directory.path);
    addTearDown(session.dispose);

    expect(session.agentSessionId, 'acp-session-1');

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
    expect(starts.map((event) => event.id), ['acp-tool-1', 'acp-tool-2']);
    expect(starts[0].title, 'Run command');
    expect(starts[0].toolKind, ToolKind.execute);
    expect(starts[0].rawInput, contains('echo hi'));
    expect(starts[1].toolKind, ToolKind.edit);

    final updates = events.whereType<DriverToolUpdated>().toList();
    expect(updates.map((event) => event.id), [
      'acp-tool-1',
      'acp-tool-1',
      'acp-tool-2',
      'acp-tool-2',
    ]);
    expect(updates[0].status, ToolStatus.inProgress);
    expect(updates[1].status, ToolStatus.completed);
    expect(
      (updates[1].content!.single as MarkdownToolContent).markdown,
      'hi\n',
    );
    expect(updates[2].status, ToolStatus.inProgress);
    expect(updates[3].status, ToolStatus.completed);
    final diff = updates[3].content!.single as DiffToolContent;
    expect(diff.path, 'a.txt');
    expect(diff.oldText, 'old\n');
    expect(diff.newText, 'new\n');

    final plan = events.whereType<DriverPlanUpdated>().single;
    expect(plan.items.single.content, 'Step one');
    expect(plan.items.single.priority, PlanPriority.high);
    expect(plan.items.single.status, PlanStatus.pending);

    final text = events
        .whereType<DriverTextDelta>()
        .map((event) => event.text)
        .join();
    expect(text, '你好，ACP 回复：hello（权限=allow-1）');

    expect((events.last as DriverTurnEnded).stopReason, StopReason.endTurn);
  });

  test('cancel sends session/cancel and ends with cancelled', () async {
    final directory = await _tempDir();
    final session = await _acpDriver().start(cwd: directory.path);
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
    expect(text, contains('ACP 回复：again'));
  });

  test('agent host maps ACP events into thread entries', () async {
    final directory = await _tempDir();
    final host = AgentHost(drivers: {'acp-test': _acpDriver()});
    addTearDown(host.close);

    final summary = await host.createSession(
      SessionsCreateParams(agentId: 'acp-test', projectPath: directory.path),
    );
    expect(summary.status, SessionStatus.ready);

    final done = Completer<void>();
    final subscription = host.events.listen((event) {
      if (!done.isCompleted &&
          event is SessionSummaryEvent &&
          event.summary.id == summary.id &&
          event.summary.status == SessionStatus.ready &&
          event.summary.title == 'hello acp') {
        done.complete();
      }
    });
    addTearDown(subscription.cancel);

    await host.prompt(summary.id, const [TextUserContent(text: 'hello acp')]);
    await done.future.timeout(const Duration(seconds: 5));

    final snapshot = host.openSession(summary.id);
    expect(snapshot.entries.map((entry) => entry.kind).toList(), [
      'user',
      'thought',
      'tool',
      'tool',
      'plan',
      'agent',
      'turn_end',
    ]);
    final tool = snapshot.entries[2] as ToolEntry;
    expect(tool.status, ToolStatus.completed);
    expect(tool.toolKind, ToolKind.execute);
    final edit = snapshot.entries[3] as ToolEntry;
    expect(edit.content.single, isA<DiffToolContent>());
    final agent = snapshot.entries[5] as AgentEntry;
    expect(agent.markdown, contains('ACP 回复：hello acp'));
  });
}
