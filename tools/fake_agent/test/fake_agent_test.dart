import 'package:athena_core/athena_core.dart';
import 'package:athena_fake_agent/athena_fake_agent.dart';
import 'package:test/test.dart';

void main() {
  test('runs a scripted turn in a stable order', () async {
    const agent = FakeAgent(chunkDelay: Duration.zero);
    final events = await agent.runTurn('hello').toList();

    expect(events.first, isA<FakeThoughtDelta>());
    expect(events.last, isA<FakeTurnEnded>());
    expect((events.last as FakeTurnEnded).stopReason, StopReason.endTurn);

    final toolStartIndex = events.indexWhere((e) => e is FakeToolStarted);
    final toolDoneIndex = events.indexWhere((e) => e is FakeToolCompleted);
    expect(toolStartIndex, greaterThan(0));
    expect(toolDoneIndex, greaterThan(toolStartIndex));

    final start = events[toolStartIndex] as FakeToolStarted;
    expect(start.toolKind, ToolKind.execute);
    expect(start.rawInput, 'hello');

    final textChunks = events
        .whereType<FakeTextDelta>()
        .map((event) => event.text)
        .join();
    expect(textChunks, contains('hello'));
  });
}
