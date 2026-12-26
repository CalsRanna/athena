import 'dart:io';

import 'device.dart';

Future<ProcessResult> _defaultRun(String executable, List<String> args) =>
    Process.run(executable, args);

/// Computer use：当前提供 macOS 屏幕截图能力。
class ComputerTools {
  ComputerTools({ProcessRunner? run, String? outputDir})
    : _run = run ?? _defaultRun,
      _outputDir = outputDir ?? Directory.systemTemp.path;

  final ProcessRunner _run;
  final String _outputDir;

  bool get available => Platform.isMacOS;

  Future<String> screenshot() async {
    if (!Platform.isMacOS) {
      throw const ComputerException('当前平台暂不支持截图');
    }
    final path =
        '$_outputDir${Platform.pathSeparator}athena-screenshot-'
        '${DateTime.now().millisecondsSinceEpoch}.png';
    final result = await _run('screencapture', ['-x', path]);
    if (result.exitCode != 0) {
      throw ComputerException('截图失败：${result.stderr}');
    }
    return path;
  }
}

/// Computer use 错误。
class ComputerException implements Exception {
  const ComputerException(this.message);

  final String message;

  @override
  String toString() => message;
}
