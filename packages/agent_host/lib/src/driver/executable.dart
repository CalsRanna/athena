import 'dart:io';

/// 在 PATH 中查找可执行文件，找不到返回 null。
String? findExecutable(String name) {
  if (name.contains(Platform.pathSeparator) || name.contains('/')) {
    return File(name).existsSync() ? name : null;
  }
  final separator = Platform.pathSeparator;
  final pathValue = Platform.environment['PATH'] ?? '';
  final suffixes = [''];
  if (Platform.isWindows) suffixes.addAll(['.exe', '.cmd', '.bat']);
  for (final directory in pathValue.split(Platform.isWindows ? ';' : ':')) {
    if (directory.isEmpty) continue;
    for (final suffix in suffixes) {
      final candidate = '$directory$separator$name$suffix';
      if (File(candidate).existsSync()) return candidate;
    }
  }
  return null;
}
