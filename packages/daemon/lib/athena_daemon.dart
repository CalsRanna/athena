/// Athena 无头守护进程：聚合各 host，向桌面端与移动端提供 RPC。
///
/// 对应 Kettu 的 `src/daemon`。
library;

export 'src/artifacts.dart';
export 'src/daemon_server.dart';
export 'src/discovery.dart';
export 'src/native/browser.dart';
export 'src/native/computer.dart';
export 'src/native/device.dart';
export 'src/native/mcp_server.dart';
export 'src/routines.dart';
export 'src/workflows.dart';
