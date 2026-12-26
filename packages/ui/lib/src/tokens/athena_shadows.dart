import 'package:flutter/material.dart';

/// 阴影与描边环 token，对齐 Kettu `tokens.css` 的 `--elevation-*` 与 `--sheet-ring`。
///
/// 数值提自 Kettu 亮色/暗色两套层级定义；在 UI 代码里用 [AthenaShadows.of] 按主题取用。
abstract final class AthenaShadows {
  // 亮色
  static const List<BoxShadow> _lightCard = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.10),
      offset: Offset(0, 1),
      blurRadius: 1,
      spreadRadius: -1,
    ),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.05),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  static const List<BoxShadow> _lightRaised = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.10),
      offset: Offset(0, 1),
      blurRadius: 1,
      spreadRadius: -1,
    ),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.05),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  static const List<BoxShadow> _lightPopover = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.16),
      offset: Offset(0, 12),
      blurRadius: 28,
      spreadRadius: -10,
    ),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.05),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  static const List<BoxShadow> _lightDialog = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.22),
      offset: Offset(0, 24),
      blurRadius: 56,
      spreadRadius: -16,
    ),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.05),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  static const List<BoxShadow> _lightFloat = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.05),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.14),
      offset: Offset(0, 10),
      blurRadius: 24,
      spreadRadius: -10,
    ),
  ];

  static const List<BoxShadow> _lightComposer = [
    BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.06), spreadRadius: 0.5),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.10),
      offset: Offset(0, 1),
      blurRadius: 1,
      spreadRadius: -1,
    ),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.05),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  static const List<BoxShadow> _lightToast = [
    BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.10), spreadRadius: 1),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.14),
      offset: Offset(0, 12),
      blurRadius: 32,
    ),
  ];

  static const List<BoxShadow> _lightHalo = [
    BoxShadow(color: Color.fromRGBO(0, 96, 226, 0.30), spreadRadius: 3),
  ];

  // 暗色
  static const List<BoxShadow> _darkCard = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.40),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  static const List<BoxShadow> _darkRaised = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.40),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  static const List<BoxShadow> _darkPopover = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.50),
      offset: Offset(0, 12),
      blurRadius: 28,
      spreadRadius: -10,
    ),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.40),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  static const List<BoxShadow> _darkDialog = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.60),
      offset: Offset(0, 24),
      blurRadius: 56,
      spreadRadius: -16,
    ),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.40),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  static const List<BoxShadow> _darkFloat = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.70),
      offset: Offset(0, 16),
      blurRadius: 36,
      spreadRadius: -16,
    ),
  ];

  static const List<BoxShadow> _darkComposer = [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.40),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  static const List<BoxShadow> _darkToast = [
    BoxShadow(color: Color.fromRGBO(255, 255, 255, 0.12), spreadRadius: 1),
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.60),
      offset: Offset(0, 12),
      blurRadius: 32,
    ),
  ];

  static const List<BoxShadow> _darkHalo = [
    BoxShadow(color: Color.fromRGBO(91, 154, 255, 0.50), spreadRadius: 3),
  ];

  /// 卡片与浮起行。
  static List<BoxShadow> card(BuildContext context) =>
      _isDark(context) ? _darkCard : _lightCard;

  /// 抬起的行（侧栏选中项、分段控件滑块）。
  static List<BoxShadow> raised(BuildContext context) =>
      _isDark(context) ? _darkRaised : _lightRaised;

  /// 弹出菜单、下拉层。
  static List<BoxShadow> popover(BuildContext context) =>
      _isDark(context) ? _darkPopover : _lightPopover;

  /// 对话框。
  static List<BoxShadow> dialog(BuildContext context) =>
      _isDark(context) ? _darkDialog : _lightDialog;

  /// 悬浮卡片与浮层。
  static List<BoxShadow> float(BuildContext context) =>
      _isDark(context) ? _darkFloat : _lightFloat;

  /// 输入框卡片。
  static List<BoxShadow> composer(BuildContext context) =>
      _isDark(context) ? _darkComposer : _lightComposer;

  /// 应用内通知。
  static List<BoxShadow> toast(BuildContext context) =>
      _isDark(context) ? _darkToast : _lightToast;

  /// 焦点光环（输入框聚焦时）。
  static List<BoxShadow> focusHalo(BuildContext context) =>
      _isDark(context) ? _darkHalo : _lightHalo;

  static bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
}
