import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

/// 界面语言。
enum AppLanguage {
  zh('zh', '中文'),
  en('en', 'English');

  const AppLanguage(this.code, this.label);

  final String code;
  final String label;
}

/// 轻量界面本地化：默认中文，可切换英文并持久化到 `desktop_prefs.json`。
class LocalePreferenceController extends ChangeNotifier {
  LocalePreferenceController({String? storePath})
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
  AppLanguage _language = AppLanguage.zh;

  AppLanguage get language => _language;

  String get label => _language.label;

  Future<void> load() async {
    final file = File(storePath);
    if (!await file.exists()) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return;
      final loaded = decoded['language'] == 'en'
          ? AppLanguage.en
          : AppLanguage.zh;
      if (loaded != _language) {
        _language = loaded;
        notifyListeners();
      }
    } on Object {
      // 偏好文件损坏时保持默认中文。
    }
  }

  Future<void> setLanguage(AppLanguage language) async {
    if (_language == language) return;
    _language = language;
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
          // 忽略损坏内容。
        }
      }
      existing['language'] = language.code;
      final temporary = File('${file.path}.tmp-$pid');
      await temporary.writeAsString(jsonEncode(existing), flush: true);
      await temporary.rename(file.path);
    } on Object {
      // 写入失败不影响本次会话。
    }
  }

  void cycle() {
    unawaited(
      setLanguage(
        _language == AppLanguage.zh ? AppLanguage.en : AppLanguage.zh,
      ),
    );
  }
}

/// 向页面暴露语言偏好控制器。
class LocalePreferenceScope
    extends InheritedNotifier<LocalePreferenceController> {
  const LocalePreferenceScope({
    super.key,
    required LocalePreferenceController controller,
    required super.child,
  }) : super(notifier: controller);

  static LocalePreferenceController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<LocalePreferenceScope>()
      ?.notifier;

  static AppLanguage languageOf(BuildContext context) =>
      maybeOf(context)?.language ?? AppLanguage.zh;
}

/// 取当前语言的字符串：中文 / English。
String l10n(BuildContext context, String zh, String en) =>
    LocalePreferenceScope.languageOf(context) == AppLanguage.en ? en : zh;
