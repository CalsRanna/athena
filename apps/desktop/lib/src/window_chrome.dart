import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// 与原生窗口壳交互的通道（macOS 上负责拖动窗口）。
abstract final class WindowChrome {
  static const MethodChannel _channel = MethodChannel('athena/window');

  /// 让系统以当前指针事件开始拖动窗口。
  static Future<void> startDragging() async {
    try {
      await _channel.invokeMethod<void>('startDragging');
    } on Object {
      // 非 macOS 平台或测试环境没有该通道，忽略即可。
    }
  }
}

/// 可拖动窗口的标题栏区域：按下即交给系统拖动窗口。
///
/// 只包裹非交互的空白处，按钮与输入框不放在其中。
class WindowDragArea extends StatelessWidget {
  const WindowDragArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => unawaited(WindowChrome.startDragging()),
      child: child,
    );
  }
}
