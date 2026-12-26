/// Athena 核心共享层：协议契约、线程模型、实体与加密。
///
/// 对应 Kettu 的 `src/shared`：所有进程与客户端共同依赖的类型和协议。
library;

export 'src/protocol/agent_protocol.dart';
export 'src/protocol/artifact_contract.dart';
export 'src/protocol/daemon_endpoint.dart';
export 'src/protocol/extension_contract.dart';
export 'src/protocol/host_contract.dart';
export 'src/protocol/json.dart';
export 'src/protocol/port_rpc.dart';
export 'src/protocol/remote_contract.dart';
export 'src/protocol/routine_contract.dart';
export 'src/protocol/support_contract.dart';
export 'src/protocol/tools_contract.dart';
export 'src/protocol/usage_contract.dart';
export 'src/protocol/workflow_contract.dart';
export 'src/protocol/workspace_contract.dart';
export 'src/session/session.dart';
export 'src/thread/thread_entry.dart';
export 'src/thread/thread_patch.dart';
export 'src/thread/tool_types.dart';
export 'src/thread/user_content.dart';

/// 工作区版本，随各包版本同步维护。
const String athenaVersion = '0.1.0';
