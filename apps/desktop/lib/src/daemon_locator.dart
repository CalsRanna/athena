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

/// 无法找到或启动 daemon 时抛出的错误（`toString` 即消息本身）。
class DaemonUnavailable implements Exception {
  const DaemonUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 找到正在运行的 daemon；开发环境下若没有则自动拉起本地 daemon。
abstract final class DaemonLocator {
  static Future<DaemonEndpoint> ensureRunning() async {
    final existing = await readDaemonEndpoint();
    if (existing != null) return existing;

    final repoRoot = _findRepoRoot();
    if (repoRoot == null) {
      throw const DaemonUnavailable(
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
    throw const DaemonUnavailable(
      'daemon 启动超时。请手动运行：'
      'dart run packages/daemon/bin/athena_daemon.dart serve',
    );
  }

  /// 依次从环境变量、当前目录和可执行文件所在目录向上查找仓库根。
  static String? _findRepoRoot() {
    final fromEnv = Platform.environment['ATHENA_REPO_ROOT'];
    if (fromEnv != null && fromEnv.trim().isNotEmpty) {
      final root = findRepoRootFrom(Directory(fromEnv));
      if (root != null) return root;
    }
    for (final start in [
      Directory.current,
      File(Platform.resolvedExecutable).parent,
    ]) {
      final root = findRepoRootFrom(start);
      if (root != null) return root;
    }
    return null;
  }

  /// 从 [start] 向上查找包含 `pubspec.yaml` 与 daemon 入口脚本的目录。
  ///
  /// `flutter run -d macos` 启动应用时当前目录可能在 app 包内部，
  /// 因此从可执行文件路径向上也能定位到开发仓库。
  static String? findRepoRootFrom(Directory start) {
    var directory = start.absolute;
    for (var depth = 0; depth < 20; depth++) {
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

  static Future<Process> _startDaemon(String repoRoot) async {
    final script =
        '$repoRoot${Platform.pathSeparator}packages'
        '${Platform.pathSeparator}daemon${Platform.pathSeparator}bin'
        '${Platform.pathSeparator}athena_daemon.dart';
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    final candidates = <String>[
      Platform.environment['ATHENA_DART'] ?? '',
      'dart',
      if (flutterRoot.isNotEmpty)
        '$flutterRoot${Platform.pathSeparator}bin'
            '${Platform.pathSeparator}cache${Platform.pathSeparator}'
            'dart-sdk${Platform.pathSeparator}bin'
            '${Platform.pathSeparator}dart',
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
    throw DaemonUnavailable('无法启动 dart 运行 daemon：$lastError');
  }
}
