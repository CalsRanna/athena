import 'dart:io';

String? _cachedDisplayName;

/// 本机用户的显示名，用于侧边栏底部的账户区。
///
/// 桌面端目前没有账户体系：macOS 上读取系统账户的全名（`id -F`，与 Kettu
/// 侧栏显示的姓名一致），其余平台取登录名并把首字母大写；取不到时返回空字符串，
/// 由界面显示本地用户占位文案。
String localUserDisplayName() {
  final cached = _cachedDisplayName;
  if (cached != null) return cached;

  var name = '';
  if (Platform.isMacOS) {
    try {
      final result = Process.runSync('id', const ['-F']);
      if (result.exitCode == 0) {
        name = (result.stdout as String).trim();
      }
    } on Object {
      // 读取失败时退回环境变量里的登录名。
    }
  }
  if (name.isEmpty) {
    final env = Platform.environment;
    final raw = (env['USER'] ?? env['USERNAME'] ?? env['LOGNAME'] ?? '').trim();
    if (raw.isNotEmpty) name = raw[0].toUpperCase() + raw.substring(1);
  }
  _cachedDisplayName = name;
  return name;
}
