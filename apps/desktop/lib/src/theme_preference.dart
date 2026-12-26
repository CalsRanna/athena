import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

/// 桌面端外观偏好（主题模式），持久化到 `<athenaHome>/desktop_prefs.json`。
class ThemePreferenceController extends ChangeNotifier {
  ThemePreferenceController({String? storePath})
    : storePath = storePath ?? _defaultPath();

  static String _defaultPath() {
    final override = Platform.environment['ATHENA_HOME'];
    final base = override != null && override.trim().isNotEmpty
        ? override
        : '${Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? Directory.current.path}'
              '${Platform.pathSeparator}.athena';
    return '$base${Platform.pathSeparator}desktop_prefs.json';
  }

  final String storePath;
  ThemeMode _mode = ThemeMode.system;

  ThemeMode get mode => _mode;

  String get label => switch (_mode) {
    ThemeMode.system => '跟随系统',
    ThemeMode.light => '浅色',
    ThemeMode.dark => '深色',
  };

  String get englishLabel => switch (_mode) {
    ThemeMode.system => 'System',
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
  };

  Future<void> load() async {
    final file = File(storePath);
    if (!await file.exists()) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return;
      final value = decoded['themeMode'];
      final loaded = switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      if (loaded != _mode) {
        _mode = loaded;
        notifyListeners();
      }
    } on Object {
      // 偏好文件损坏时保留默认值。
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    try {
      final file = File(storePath);
      await file.parent.create(recursive: true);
      final existing = <String, Object?>{};
      if (await file.exists()) {
        try {
          final decoded = jsonDecode(await file.readAsString());
          if (decoded is Map) {
            existing.addAll(decoded.cast<String, Object?>());
          }
        } on Object {
          // 忽略损坏内容，重写偏好文件。
        }
      }
      existing['themeMode'] = switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
      final temporary = File('${file.path}.tmp-$pid');
      await temporary.writeAsString(jsonEncode(existing), flush: true);
      await temporary.rename(file.path);
    } on Object {
      // 写入失败不影响本次会话的外观切换。
    }
  }

  void cycle() {
    final next = switch (_mode) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    unawaited(setMode(next));
  }
}

/// 向页面暴露主题偏好控制器。
class ThemePreferenceScope
    extends InheritedNotifier<ThemePreferenceController> {
  const ThemePreferenceScope({
    super.key,
    required ThemePreferenceController controller,
    required super.child,
  }) : super(notifier: controller);

  static ThemePreferenceController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ThemePreferenceScope>()
      ?.notifier;
}
