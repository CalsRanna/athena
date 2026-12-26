/// 脚本化的假 Agent：不调用任何模型，按固定剧本流式产出事件。
///
/// 供 agent host 的假驱动与测试使用；CLI 见 `bin/fake_agent.dart`。
library;

import 'dart:async';

import 'package:athena_core/athena_core.dart';

/// 假 Agent 一次回合产出的事件。
sealed class FakeAgentEvent {
  const FakeAgentEvent();
}

/// 思考文本增量。
final class FakeThoughtDelta extends FakeAgentEvent {
  const FakeThoughtDelta(this.text);

  final String text;
}

/// 回复文本增量。
final class FakeTextDelta extends FakeAgentEvent {
  const FakeTextDelta(this.text);

  final String text;
}

/// 一次工具调用开始。
final class FakeToolStarted extends FakeAgentEvent {
  const FakeToolStarted({
    required this.id,
    required this.title,
    required this.toolKind,
    required this.rawInput,
  });

  final String id;
  final String title;
  final ToolKind toolKind;
  final String rawInput;
}

/// 工具调用完成并给出输出。
final class FakeToolCompleted extends FakeAgentEvent {
  const FakeToolCompleted({required this.id, required this.markdown});

  final String id;
  final String markdown;
}

/// 回合用量（假数据，便于测试用量面板）。
final class FakeUsage extends FakeAgentEvent {
  const FakeUsage({required this.inputTokens, required this.outputTokens});

  final int inputTokens;
  final int outputTokens;
}

/// 回合结束。
final class FakeTurnEnded extends FakeAgentEvent {
  const FakeTurnEnded({this.stopReason = StopReason.endTurn});

  final StopReason stopReason;
}

/// 假 Agent：每次提示都按固定剧本流式输出。
///
/// 剧本：思考增量 → 工具调用（echo）→ 回复文本增量 → 回合结束。
class FakeAgent {
  const FakeAgent({this.chunkDelay = const Duration(milliseconds: 30)});

  /// 每个事件之间的停顿，便于观察流式效果；测试里可设为 [Duration.zero]。
  final Duration chunkDelay;

  /// 运行一次回合，产出事件流；取消订阅即停止。
  Stream<FakeAgentEvent> runTurn(String prompt) async* {
    yield const FakeThoughtDelta('先想一下怎么回答。');
    await _pause();

    yield FakeToolStarted(
      id: 'fake-tool-1',
      title: 'echo',
      toolKind: ToolKind.execute,
      rawInput: prompt,
    );
    await _pause();

    yield const FakeToolCompleted(id: 'fake-tool-1', markdown: 'echo: ok');
    await _pause();

    final reply = '你好，这是 fake agent 的流式回复：$prompt';
    for (final chunk in _chunks(reply)) {
      yield FakeTextDelta(chunk);
      await _pause();
    }

    yield FakeUsage(inputTokens: prompt.length, outputTokens: reply.length);
    yield const FakeTurnEnded();
  }

  Future<void> _pause() async {
    if (chunkDelay > Duration.zero) {
      await Future<void>.delayed(chunkDelay);
    }
  }
}

/// 把文本切成固定大小的小块（按 UTF-16 码元，足够覆盖中文与 ASCII）。
Iterable<String> _chunks(String text, {int size = 4}) sync* {
  for (var i = 0; i < text.length; i += size) {
    yield text.substring(i, i + size > text.length ? text.length : i + size);
  }
}
