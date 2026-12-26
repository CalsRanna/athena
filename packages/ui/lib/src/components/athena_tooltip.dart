import 'package:flutter/material.dart';

/// 轻量封装：让所有提示走主题里的 `tooltipTheme`。
class AthenaTooltip extends StatelessWidget {
  const AthenaTooltip({super.key, required this.message, required this.child});

  final String message;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(message: message, child: child);
  }
}
