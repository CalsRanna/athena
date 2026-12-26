import 'dart:async';

import 'package:athena_desktop/src/l10n.dart';
import 'package:athena_desktop/src/theme_preference.dart';
import 'package:athena_desktop/ui/athena_workbench_page.dart';
import 'package:athena_ui/athena_ui.dart';
import 'package:flutter/material.dart';

void main() {
  AthenaIcons.ensureTreeShaking();
  runApp(const AthenaApp());
}

class AthenaApp extends StatefulWidget {
  const AthenaApp({
    super.key,
    this.home,
    this.themeController,
    this.localeController,
  });

  /// 应用首页（测试可替换）。
  final Widget? home;

  /// 可注入的主题偏好控制器（测试用）；省略时使用默认持久化路径。
  final ThemePreferenceController? themeController;

  /// 可注入的语言偏好控制器（测试用）。
  final LocalePreferenceController? localeController;

  @override
  State<AthenaApp> createState() => _AthenaAppState();
}

class _AthenaAppState extends State<AthenaApp> {
  late final ThemePreferenceController _themeController;
  late final LocalePreferenceController _localeController;
  late final bool _ownsThemeController;
  late final bool _ownsLocaleController;

  @override
  void initState() {
    super.initState();
    _ownsThemeController = widget.themeController == null;
    _themeController = widget.themeController ?? ThemePreferenceController();
    _ownsLocaleController = widget.localeController == null;
    _localeController = widget.localeController ?? LocalePreferenceController();
    unawaited(_themeController.load());
    unawaited(_localeController.load());
  }

  @override
  void dispose() {
    if (_ownsThemeController) _themeController.dispose();
    if (_ownsLocaleController) _localeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemePreferenceScope(
      controller: _themeController,
      child: LocalePreferenceScope(
        controller: _localeController,
        child: ListenableBuilder(
          listenable: Listenable.merge([_themeController, _localeController]),
          builder: (context, _) => MaterialApp(
            title: 'Athena',
            theme: AthenaTheme.light(),
            darkTheme: AthenaTheme.dark(),
            themeMode: _themeController.mode,
            debugShowCheckedModeBanner: false,
            home: widget.home ?? const AthenaWorkbenchPage(),
          ),
        ),
      ),
    );
  }
}
