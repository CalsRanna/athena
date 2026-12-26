import 'package:athena_core/athena_core.dart';
import 'package:athena_fake_agent/athena_fake_agent.dart';

import 'driver.dart';

/// 把内置的假 Agent 包装为驱动，用于开发与测试。
class FakeAgentDriver implements AgentDriver {
  const FakeAgentDriver({this.agent = const FakeAgent()});

  final FakeAgent agent;

  @override
  String get id => 'fake';

  @override
  String get name => 'Fake Agent（内置）';

  @override
  String? get executable => null;

  @override
  bool get isAvailable => true;

  @override
  Future<AgentSession> start({
    required String cwd,
    Map<String, String>? environment,
  }) async => _FakeAgentSession(agent);
}

class _FakeAgentSession implements AgentSession {
  _FakeAgentSession(this.agent);

  final FakeAgent agent;

  @override
  String? get agentSessionId => null;

  @override
  Stream<DriverEvent> runTurn(AgentTurnInput input) async* {
    await for (final event in agent.runTurn(input.text)) {
      yield switch (event) {
        FakeThoughtDelta(:final text) => DriverThoughtDelta(text),
        FakeToolStarted(
          :final id,
          :final title,
          :final toolKind,
          :final rawInput,
        ) =>
          DriverToolStarted(
            id: id,
            title: title,
            toolKind: toolKind,
            rawInput: rawInput,
          ),
        FakeToolCompleted(:final id, :final markdown) => DriverToolUpdated(
          id: id,
          status: ToolStatus.completed,
          content: [MarkdownToolContent(markdown: markdown)],
        ),
        FakeTextDelta(:final text) => DriverTextDelta(text),
        FakeUsage(:final inputTokens, :final outputTokens) => DriverUsage(
          TurnUsage(
            models: [
              TurnModelUsage(
                model: 'fake-model',
                input: inputTokens,
                output: outputTokens,
                cacheRead: 0,
                cacheWrite: 0,
                costUsd: 0,
              ),
            ],
            costUsd: 0,
          ),
        ),
        FakeTurnEnded(:final stopReason) => DriverTurnEnded(
          stopReason: stopReason,
        ),
      };
    }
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
