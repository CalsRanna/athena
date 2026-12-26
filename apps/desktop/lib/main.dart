import 'package:athena_desktop/ui/athena_workbench_page.dart';
import 'package:athena_ui/athena_ui.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const AthenaApp());
}

class AthenaApp extends StatelessWidget {
  const AthenaApp({super.key, this.home});

  /// 应用首页（测试可替换）。
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Athena',
      theme: AthenaTheme.light(),
      darkTheme: AthenaTheme.dark(),
      home: home ?? const AthenaWorkbenchPage(),
    );
  }
}
