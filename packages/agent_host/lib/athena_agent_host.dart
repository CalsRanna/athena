/// Agent 编排层：会话、项目、git 与 worktree。
///
/// 对应 Kettu 的 `src/agent-host`：驱动本机编码 Agent CLI，维护会话与线程模型。
library;

export 'src/agent_host.dart';
export 'src/driver/acp_driver.dart';
export 'src/driver/claude_driver.dart';
export 'src/driver/codex_driver.dart';
export 'src/driver/pi_driver.dart';
export 'src/worktree.dart';
