import 'package:flutter/painting.dart';

/// 字体族 token。界面用平台系统字体（对应 Kettu `--font-sans`）。
abstract final class AthenaFontFamily {
  /// `null` 表示沿用平台默认界面字体（macOS SF Pro / Windows Segoe UI）。
  static const String? sans = null;

  /// 代码字体（对应 Kettu `--font-mono`）。字体文件随 UI 资源后续打包。
  static const String mono = 'JetBrains Mono';
}

/// 字重 token（`--weight-*`）。
abstract final class AthenaFontWeight {
  static const FontWeight normal = FontWeight.w400;
  static const FontWeight medium = FontWeight.w500;
  static const FontWeight semibold = FontWeight.w600;
  static const FontWeight bold = FontWeight.w700;
}

/// 文本样式 token。
///
/// 样式本身不含颜色，使用时用 `context.colors` 取色：
/// `AthenaTextStyles.body.copyWith(color: context.colors.textPrimary)`。
abstract final class AthenaTextStyles {
  /// 11/14，极小标签。
  static const TextStyle micro = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 11,
    height: 14 / 11,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 12/16，辅助说明。
  static const TextStyle caption = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 12/16，加粗辅助说明。
  static const TextStyle captionStrong = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: AthenaFontWeight.medium,
  );

  /// 13/18，控件内文字（Kettu `--ui-size`）。
  static const TextStyle label = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: AthenaFontWeight.medium,
  );

  /// 13/18，普通字重控件文字。
  static const TextStyle ui = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 14/20，正文。
  static const TextStyle body = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 14/22，会话正文（Kettu `--line-height-prose` 1.6）。
  static const TextStyle prose = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 14,
    height: 22 / 14,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 14/20，加粗正文。
  static const TextStyle bodyStrong = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: AthenaFontWeight.semibold,
  );

  /// 15/20，小标题。
  static const TextStyle titleSmall = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: AthenaFontWeight.semibold,
  );

  /// 18/24，区块标题。
  static const TextStyle title = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: AthenaFontWeight.semibold,
  );

  /// 22/28，页面标题。
  static const TextStyle heading = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 22,
    height: 28 / 22,
    fontWeight: AthenaFontWeight.bold,
  );

  /// 13/20，等宽代码。
  static const TextStyle code = TextStyle(
    fontFamily: AthenaFontFamily.mono,
    fontSize: 13,
    height: 20 / 13,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 12/16，小号等宽代码。
  static const TextStyle codeSmall = TextStyle(
    fontFamily: AthenaFontFamily.mono,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 12/20，行内代码。
  static const TextStyle codeInline = TextStyle(
    fontFamily: AthenaFontFamily.mono,
    fontSize: 12.5,
    height: 20 / 12.5,
    fontWeight: AthenaFontWeight.normal,
  );
}
