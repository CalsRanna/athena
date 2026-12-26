import 'acp_driver.dart';
import 'claude_driver.dart';
import 'codex_driver.dart';
import 'driver.dart';
import 'fake_driver.dart';
import 'pi_driver.dart';

/// 默认可用的 Agent 驱动集合（按 UI 展示顺序）。
List<AgentDriver> defaultDrivers() => const [
  FakeAgentDriver(),
  ClaudeDriver(),
  CodexDriver(),
  PiDriver(),
  AcpDriver(id: 'antigravity', name: 'Antigravity', executable: 'agy'),
  AcpDriver(id: 'opencode', name: 'OpenCode', executable: 'opencode'),
];
