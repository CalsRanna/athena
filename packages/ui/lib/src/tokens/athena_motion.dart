import 'package:flutter/animation.dart';

/// 动效 token：时长与缓动曲线，对齐 Kettu `theme.css` 的 `--duration-*` 与 `--ease-*`。
abstract final class AthenaMotion {
  static const Duration instant = Duration(milliseconds: 60);
  static const Duration xs = Duration(milliseconds: 120);
  static const Duration sm = Duration(milliseconds: 140);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration md = Duration(milliseconds: 160);
  static const Duration base = Duration(milliseconds: 180);
  static const Duration frameRise = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 220);
  static const Duration lg = Duration(milliseconds: 260);
  static const Duration slower = Duration(milliseconds: 450);
  static const Duration pulse = Duration(milliseconds: 1400);

  /// 悬停提示出现前的延迟。
  static const Duration tooltipWait = Duration(milliseconds: 350);

  /// 流式文字光标的呼吸周期。
  static const Duration caret = Duration(milliseconds: 1000);

  /// 标准缓动（`--ease-out-quint`）。
  static const Curve standard = Cubic(0.22, 1, 0.36, 1);

  /// `--ease-out-quart`
  static const Curve outQuart = Cubic(0.165, 0.84, 0.44, 1);

  /// `--ease-out-expo`
  static const Curve outExpo = Cubic(0.16, 1, 0.3, 1);

  /// 折叠/展开（`--ease-fold`）。
  static const Curve fold = Cubic(0.32, 0.72, 0, 1);

  static const Curve linear = Curves.linear;
}
