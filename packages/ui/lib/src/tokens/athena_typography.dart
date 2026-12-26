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
///
/// 字号档位集中在 11–16px，每 1px 一档；行高随字号缩放（小字约 1.4，正文 1.5，
/// 会话正文 1.64），大标题收紧字距，数字统计使用等宽数字（tabular figures）。
abstract final class AthenaTextStyles {
  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  /// 11/15，极小标签；略放宽字距以便小字号辨认。
  static const TextStyle micro = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 11,
    height: 15 / 11,
    letterSpacing: 0.2,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 12/17，辅助说明。
  static const TextStyle caption = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 12,
    height: 17 / 12,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 12/17，加粗辅助说明。
  static const TextStyle captionStrong = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 12,
    height: 17 / 12,
    fontWeight: AthenaFontWeight.medium,
  );

  /// 13/18，控件内文字（Kettu `--ui-size`）。
  static const TextStyle label = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: AthenaFontWeight.medium,
  );

  /// 13/19，普通字重控件文字。
  static const TextStyle ui = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 13,
    height: 19 / 13,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 14/21，正文（约 1.5 倍行高）。
  static const TextStyle body = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 14,
    height: 21 / 14,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 14/23，会话正文（约 1.64 倍行高，对齐 Kettu 的 `--line-height-prose`）。
  static const TextStyle prose = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 14,
    height: 23 / 14,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 14/21，加粗正文。
  static const TextStyle bodyStrong = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 14,
    height: 21 / 14,
    fontWeight: AthenaFontWeight.semibold,
  );

  /// 15/21，小标题；字距略收紧。
  static const TextStyle titleSmall = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 15,
    height: 21 / 15,
    letterSpacing: -0.1,
    fontWeight: AthenaFontWeight.semibold,
  );

  /// 18/25，区块标题。
  static const TextStyle title = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 18,
    height: 25 / 18,
    letterSpacing: -0.2,
    fontWeight: AthenaFontWeight.semibold,
  );

  /// 22/29，页面标题。
  static const TextStyle heading = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 22,
    height: 29 / 22,
    letterSpacing: -0.4,
    fontWeight: AthenaFontWeight.bold,
  );

  /// 13/18，等宽数字（用量、计数等会跳动的数字）。
  static const TextStyle numeric = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: AthenaFontWeight.medium,
    fontFeatures: _tabular,
  );

  /// 12/17，小号等宽数字。
  static const TextStyle numericSmall = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 12,
    height: 17 / 12,
    fontWeight: AthenaFontWeight.normal,
    fontFeatures: _tabular,
  );

  /// 11/15，极小号等宽数字（时间戳、计数角标）。
  static const TextStyle numericMicro = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 11,
    height: 15 / 11,
    fontWeight: AthenaFontWeight.normal,
    fontFeatures: _tabular,
  );

  /// 18/25，大号等宽数字（统计数值）。
  static const TextStyle numericTitle = TextStyle(
    fontFamily: AthenaFontFamily.sans,
    fontSize: 18,
    height: 25 / 18,
    letterSpacing: -0.2,
    fontWeight: AthenaFontWeight.semibold,
    fontFeatures: _tabular,
  );

  /// 13/21，等宽代码。
  static const TextStyle code = TextStyle(
    fontFamily: AthenaFontFamily.mono,
    fontSize: 13,
    height: 21 / 13,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 12/19，小号等宽代码。
  static const TextStyle codeSmall = TextStyle(
    fontFamily: AthenaFontFamily.mono,
    fontSize: 12,
    height: 19 / 12,
    fontWeight: AthenaFontWeight.normal,
  );

  /// 12.5/20，行内代码。
  static const TextStyle codeInline = TextStyle(
    fontFamily: AthenaFontFamily.mono,
    fontSize: 12.5,
    height: 20 / 12.5,
    fontWeight: AthenaFontWeight.normal,
  );
}
