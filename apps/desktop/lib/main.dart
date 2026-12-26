import 'dart:async';

import 'package:athena_desktop/src/theme_preference.dart';
import 'package:athena_desktop/ui/athena_workbench_page.dart';
import 'package:athena_ui/athena_ui.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const AthenaApp());
}

class AthenaApp extends StatefulWidget {
  const AthenaApp({super.key, this.home, this.themeController});

  /// 应用首页（测试可替换）。
  final Widget? home;

  /// 可注入的主题偏好控制器（测试用）；省略时使用默认持久化路径。
  final ThemePreferenceController? themeController;

  @override
  State<AthenaApp> createState() => _AthenaAppState();
}

class _AthenaAppState extends State<AthenaApp> {
  late final ThemePreferenceController _themeController;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.themeController == null;
    _themeController = widget.themeController ?? ThemePreferenceController();
    unawaited(_themeController.load());
  }

  @override
  void dispose() {
    if (_ownsController) _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemePreferenceScope(
      controller: _themeController,
      child: ListenableBuilder(
        listenable: _themeController,
        builder: (context, _) => MaterialApp(
          title: 'Athena',
          theme: AthenaTheme.light(),
          darkTheme: AthenaTheme.dark(),
          themeMode: _themeController.mode,
          home: widget.home ?? const AthenaWorkbenchPage(),
        ),
      ),
    );
  }
}
