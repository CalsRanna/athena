import 'dart:io';

import 'package:athena_fake_agent/athena_fake_agent.dart';

Future<void> main(List<String> args) async {
  final prompt = args.isEmpty ? 'ping' : args.join(' ');
  const agent = FakeAgent(chunkDelay: Duration(milliseconds: 10));

  await for (final event in agent.runTurn(prompt)) {
    switch (event) {
      case FakeThoughtDelta(:final text):
        stdout.writeln('[thought] $text');
      case FakeToolStarted(:final id, :final title, :final rawInput):
        stdout.writeln('[tool:start] $id $title: $rawInput');
      case FakeToolCompleted(:final id, :final markdown):
        stdout.writeln('[tool:done] $id $markdown');
      case FakeTextDelta(:final text):
        stdout.writeln('[text] $text');
      case FakeUsage(:final inputTokens, :final outputTokens):
        stdout.writeln('[usage] input=$inputTokens output=$outputTokens');
      case FakeTurnEnded(:final stopReason):
        stdout.writeln('[turn_end] ${stopReason.wireName}');
    }
  }
}
