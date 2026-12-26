import 'dart:async';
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

/// 读取 daemon 发现文件；文件缺失或损坏时返回 null。
Future<DaemonEndpoint?> readDaemonEndpoint({String? path}) async {
  final file = File(path ?? daemonDiscoveryPath());
  try {
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    return DaemonEndpoint.fromJson(jsonValueMap(decoded, 'daemon.json'));
  } on Object {
    return null;
  }
}

/// 找到正在运行的 daemon；开发环境下若没有则自动拉起本地 daemon。
abstract final class DaemonLocator {
  static Future<DaemonEndpoint> ensureRunning() async {
    final existing = await readDaemonEndpoint();
    if (existing != null) return existing;

    final repoRoot = _findRepoRoot(Directory.current);
    if (repoRoot == null) {
      throw StateError(
        '没有找到正在运行的 daemon。请先在仓库根目录执行：'
        'dart run packages/daemon/bin/athena_daemon.dart serve',
      );
    }

    final process = await _startDaemon(repoRoot);
    // 持续读取输出，避免子进程因管道写满而阻塞。
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());

    for (var attempt = 0; attempt < 150; attempt++) {
      final endpoint = await readDaemonEndpoint();
      if (endpoint != null) return endpoint;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    throw StateError(
      'daemon 启动超时。请手动运行：'
      'dart run packages/daemon/bin/athena_daemon.dart serve',
    );
  }

  static Future<Process> _startDaemon(String repoRoot) async {
    final script =
        '$repoRoot${Platform.pathSeparator}packages'
        '${Platform.pathSeparator}daemon${Platform.pathSeparator}bin'
        '${Platform.pathSeparator}athena_daemon.dart';
    final candidates = <String>[
      Platform.environment['ATHENA_DART'] ?? '',
      'dart',
      '/opt/homebrew/bin/dart',
      '/usr/local/bin/dart',
    ].where((candidate) => candidate.isNotEmpty);

    Object? lastError;
    for (final executable in candidates) {
      try {
        return await Process.start(executable, [
          script,
          'serve',
        ], workingDirectory: repoRoot);
      } on ProcessException catch (error) {
        lastError = error;
      }
    }
    throw StateError('无法启动 dart 运行 daemon：$lastError');
  }

  static String? _findRepoRoot(Directory start) {
    var directory = start.absolute;
    for (var depth = 0; depth < 8; depth++) {
      final pubspec = File(
        '${directory.path}${Platform.pathSeparator}pubspec.yaml',
      );
      final daemon = File(
        '${directory.path}${Platform.pathSeparator}packages'
        '${Platform.pathSeparator}daemon${Platform.pathSeparator}bin'
        '${Platform.pathSeparator}athena_daemon.dart',
      );
      if (pubspec.existsSync() && daemon.existsSync()) return directory.path;
      final parent = directory.parent;
      if (parent.path == directory.path) break;
      directory = parent;
    }
    return null;
  }
}
