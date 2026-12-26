/// Kettu 与 Agent 通信所用的协议种类（移植自 `src/shared/agent-protocol.ts`）。
///
/// 每种协议在 agent host 中对应一个驱动。
library;

enum AgentProtocol {
  acp('acp'),
  acpFolders('acp-folders'),
  acpProviders('acp-providers'),
  claudeSdk('claude-sdk'),
  clineSdk('cline-sdk'),
  codexAppServer('codex-app-server'),
  dshSdk('dsh-sdk'),
  external('external'),
  opencodeServer('opencode-server'),
  piRpc('pi-rpc'),
  zcodeCli('zcode-cli');

  const AgentProtocol(this.wireName);

  final String wireName;

  static AgentProtocol fromWire(String value) => values.firstWhere(
    (protocol) => protocol.wireName == value,
    orElse: () => throw FormatException('Unknown AgentProtocol: $value'),
  );
}
