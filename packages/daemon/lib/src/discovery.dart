import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

/// Athena 数据目录：`ATHENA_HOME` 优先，否则 `~/.athena`。
String athenaHome() {
  final override = Platform.environment['ATHENA_HOME'];
  if (override != null && override.trim().isNotEmpty) return override;
  final home =
      Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'] ??
      Directory.current.path;
  return '$home${Platform.pathSeparator}.athena';
}

/// daemon 发现文件路径（`<athenaHome>/daemon.json`）。
String daemonDiscoveryPath() =>
    '${athenaHome()}${Platform.pathSeparator}daemon.json';

/// 读写 `daemon.json`（桌面端与 CLI 都通过它找到正在运行的 daemon）。
abstract final class DaemonDiscovery {
  static Future<DaemonEndpoint?> read({String? path}) async {
    final file = File(path ?? daemonDiscoveryPath());
    try {
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      return DaemonEndpoint.fromJson(jsonValueMap(decoded, 'daemon.json'));
    } on Object {
      return null;
    }
  }

  static Future<void> write(DaemonEndpoint endpoint, {String? path}) async {
    final file = File(path ?? daemonDiscoveryPath());
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp-$pid');
    await temporary.writeAsString(jsonEncode(endpoint.toJson()));
    await temporary.rename(file.path);
  }

  /// 仅当发现文件里的 pid 等于 [pid] 时删除，避免删掉后来者的文件。
  static Future<void> remove({String? path, required int pid}) async {
    final endpoint = await read(path: path);
    if (endpoint == null || endpoint.pid != pid) return;
    try {
      await File(path ?? daemonDiscoveryPath()).delete();
    } on Object {
      // 已被删除或不可写，忽略。
    }
  }
}
