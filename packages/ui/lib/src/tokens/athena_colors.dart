import 'dart:ui' show Color;

/// 语义色板，亮/暗各一份。
///
/// 数值取自 Kettu `src/renderer/src/styles/tokens.css`（亮色 `:root`，
/// 暗色 `[data-theme='dark']`）。这是唯一允许出现颜色字面量的文件。
class AthenaColors {
  const AthenaColors({
    required this.bgApp,
    required this.bgSidebar,
    required this.bgSurface,
    required this.bgSubtle,
    required this.bgRaised,
    required this.bgHover,
    required this.bgSelected,
    required this.borderSubtle,
    required this.borderDefault,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textPlaceholder,
    required this.textDisabled,
    required this.iconDefault,
    required this.syntaxKeyword,
    required this.syntaxString,
    required this.syntaxNumber,
    required this.syntaxFunction,
    required this.syntaxType,
    required this.syntaxComment,
    required this.accent,
    required this.attention,
    required this.controlOn,
    required this.success,
    required this.warning,
    required this.info,
    required this.danger,
    required this.onFill,
    required this.scrim,
    required this.diffAdd,
    required this.diffAddWord,
    required this.diffDel,
    required this.diffDelWord,
    required this.diffMod,
    required this.diffModWord,
    required this.diffModAccent,
    required this.diffGone,
    required this.diffGoneWord,
  });

  // 背景
  final Color bgApp;
  final Color bgSidebar;
  final Color bgSurface;
  final Color bgSubtle;
  final Color bgRaised;
  final Color bgHover;
  final Color bgSelected;

  // 边框
  final Color borderSubtle;
  final Color borderDefault;
  final Color borderStrong;

  // 文本与图标
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color textPlaceholder;
  final Color textDisabled;
  final Color iconDefault;

  // 语法高亮
  final Color syntaxKeyword;
  final Color syntaxString;
  final Color syntaxNumber;
  final Color syntaxFunction;
  final Color syntaxType;
  final Color syntaxComment;

  // 强调与状态
  /// 品牌橙（Kettu `--send`），运行中/发送等主强调色。
  final Color accent;

  /// 等待与待处理提示。
  final Color attention;

  /// 选中控件的实心色。
  final Color controlOn;

  final Color success;
  final Color warning;
  final Color info;
  final Color danger;

  /// 实心填充上的文字。
  final Color onFill;

  /// 模态遮罩。
  final Color scrim;

  // Diff
  final Color diffAdd;
  final Color diffAddWord;
  final Color diffDel;
  final Color diffDelWord;
  final Color diffMod;
  final Color diffModWord;
  final Color diffModAccent;
  final Color diffGone;
  final Color diffGoneWord;

  static const AthenaColors light = AthenaColors(
    bgApp: Color(0xFFFFFFFF),
    bgSidebar: Color(0xFFF8F8F8),
    bgSurface: Color(0xFFFFFFFF),
    bgSubtle: Color(0xFFF4F4F5),
    bgRaised: Color(0xFFFFFFFF),
    bgHover: Color.fromRGBO(0, 0, 0, 0.04),
    bgSelected: Color.fromRGBO(0, 0, 0, 0.06),
    borderSubtle: Color.fromRGBO(0, 0, 0, 0.06),
    borderDefault: Color.fromRGBO(0, 0, 0, 0.10),
    borderStrong: Color.fromRGBO(0, 0, 0, 0.16),
    textPrimary: Color(0xFF383838),
    textSecondary: Color(0xFF5C5C5C),
    textTertiary: Color(0xFF686868),
    textPlaceholder: Color(0xFF686868),
    textDisabled: Color(0xFF949494),
    iconDefault: Color(0xFF636363),
    syntaxKeyword: Color(0xFF8250DF),
    syntaxString: Color(0xFF1A7F4B),
    syntaxNumber: Color(0xFFB05800),
    syntaxFunction: Color(0xFF2463C7),
    syntaxType: Color(0xFF8A6100),
    syntaxComment: Color(0xFF8A929C),
    accent: Color(0xFFF2581B),
    attention: Color(0xFFC2410C),
    controlOn: Color(0xFF0060E2),
    success: Color(0xFF2E7550),
    warning: Color(0xFF936600),
    info: Color(0xFF48525F),
    danger: Color(0xFFAC3B2D),
    onFill: Color(0xFFFFFFFF),
    scrim: Color.fromRGBO(16, 22, 30, 0.30),
    diffAdd: Color.fromRGBO(26, 127, 75, 0.09),
    diffAddWord: Color.fromRGBO(26, 127, 75, 0.22),
    diffDel: Color.fromRGBO(207, 34, 46, 0.07),
    diffDelWord: Color.fromRGBO(207, 34, 46, 0.20),
    diffMod: Color.fromRGBO(0, 114, 226, 0.075),
    diffModWord: Color.fromRGBO(0, 114, 226, 0.18),
    diffModAccent: Color(0xFF2F7FD6),
    diffGone: Color.fromRGBO(98, 109, 124, 0.13),
    diffGoneWord: Color.fromRGBO(98, 109, 124, 0.24),
  );

  static const AthenaColors dark = AthenaColors(
    bgApp: Color(0xFF141416),
    bgSidebar: Color(0xFF0E0E10),
    bgSurface: Color(0xFF212124),
    bgSubtle: Color(0xFF2A2A2D),
    bgRaised: Color(0xFF2A2A2D),
    bgHover: Color.fromRGBO(255, 255, 255, 0.06),
    bgSelected: Color.fromRGBO(255, 255, 255, 0.08),
    borderSubtle: Color.fromRGBO(255, 255, 255, 0.08),
    borderDefault: Color.fromRGBO(255, 255, 255, 0.12),
    borderStrong: Color.fromRGBO(255, 255, 255, 0.18),
    textPrimary: Color(0xFFD0D0D0),
    textSecondary: Color(0xFFABABAD),
    textTertiary: Color(0xFF98989B),
    textPlaceholder: Color(0xFF98989B),
    textDisabled: Color(0xFF6E6E72),
    iconDefault: Color(0xFFA5A5A7),
    syntaxKeyword: Color(0xFFC29BFF),
    syntaxString: Color(0xFF5CC08E),
    syntaxNumber: Color(0xFFF0A35E),
    syntaxFunction: Color(0xFF79B0FF),
    syntaxType: Color(0xFFE3B341),
    syntaxComment: Color(0xFF7D8590),
    accent: Color(0xFFF2581B),
    attention: Color(0xFFFB8A55),
    controlOn: Color(0xFF5B9AFF),
    success: Color(0xFF6FBF8F),
    warning: Color(0xFFD9B463),
    info: Color(0xFFAEB6C1),
    danger: Color(0xFFEA8A7D),
    onFill: Color(0xFFFFFFFF),
    scrim: Color.fromRGBO(0, 0, 0, 0.50),
    diffAdd: Color.fromRGBO(63, 185, 120, 0.12),
    diffAddWord: Color.fromRGBO(63, 185, 120, 0.28),
    diffDel: Color.fromRGBO(248, 81, 73, 0.10),
    diffDelWord: Color.fromRGBO(248, 81, 73, 0.28),
    diffMod: Color.fromRGBO(91, 154, 255, 0.11),
    diffModWord: Color.fromRGBO(91, 154, 255, 0.27),
    diffModAccent: Color(0xFF69A6F8),
    diffGone: Color.fromRGBO(154, 164, 178, 0.14),
    diffGoneWord: Color.fromRGBO(154, 164, 178, 0.26),
  );

  static AthenaColors lerp(AthenaColors a, AthenaColors b, double t) {
    if (t == 0) return a;
    if (t == 1) return b;
    return AthenaColors(
      bgApp: Color.lerp(a.bgApp, b.bgApp, t)!,
      bgSidebar: Color.lerp(a.bgSidebar, b.bgSidebar, t)!,
      bgSurface: Color.lerp(a.bgSurface, b.bgSurface, t)!,
      bgSubtle: Color.lerp(a.bgSubtle, b.bgSubtle, t)!,
      bgRaised: Color.lerp(a.bgRaised, b.bgRaised, t)!,
      bgHover: Color.lerp(a.bgHover, b.bgHover, t)!,
      bgSelected: Color.lerp(a.bgSelected, b.bgSelected, t)!,
      borderSubtle: Color.lerp(a.borderSubtle, b.borderSubtle, t)!,
      borderDefault: Color.lerp(a.borderDefault, b.borderDefault, t)!,
      borderStrong: Color.lerp(a.borderStrong, b.borderStrong, t)!,
      textPrimary: Color.lerp(a.textPrimary, b.textPrimary, t)!,
      textSecondary: Color.lerp(a.textSecondary, b.textSecondary, t)!,
      textTertiary: Color.lerp(a.textTertiary, b.textTertiary, t)!,
      textPlaceholder: Color.lerp(a.textPlaceholder, b.textPlaceholder, t)!,
      textDisabled: Color.lerp(a.textDisabled, b.textDisabled, t)!,
      iconDefault: Color.lerp(a.iconDefault, b.iconDefault, t)!,
      syntaxKeyword: Color.lerp(a.syntaxKeyword, b.syntaxKeyword, t)!,
      syntaxString: Color.lerp(a.syntaxString, b.syntaxString, t)!,
      syntaxNumber: Color.lerp(a.syntaxNumber, b.syntaxNumber, t)!,
      syntaxFunction: Color.lerp(a.syntaxFunction, b.syntaxFunction, t)!,
      syntaxType: Color.lerp(a.syntaxType, b.syntaxType, t)!,
      syntaxComment: Color.lerp(a.syntaxComment, b.syntaxComment, t)!,
      accent: Color.lerp(a.accent, b.accent, t)!,
      attention: Color.lerp(a.attention, b.attention, t)!,
      controlOn: Color.lerp(a.controlOn, b.controlOn, t)!,
      success: Color.lerp(a.success, b.success, t)!,
      warning: Color.lerp(a.warning, b.warning, t)!,
      info: Color.lerp(a.info, b.info, t)!,
      danger: Color.lerp(a.danger, b.danger, t)!,
      onFill: Color.lerp(a.onFill, b.onFill, t)!,
      scrim: Color.lerp(a.scrim, b.scrim, t)!,
      diffAdd: Color.lerp(a.diffAdd, b.diffAdd, t)!,
      diffAddWord: Color.lerp(a.diffAddWord, b.diffAddWord, t)!,
      diffDel: Color.lerp(a.diffDel, b.diffDel, t)!,
      diffDelWord: Color.lerp(a.diffDelWord, b.diffDelWord, t)!,
      diffMod: Color.lerp(a.diffMod, b.diffMod, t)!,
      diffModWord: Color.lerp(a.diffModWord, b.diffModWord, t)!,
      diffModAccent: Color.lerp(a.diffModAccent, b.diffModAccent, t)!,
      diffGone: Color.lerp(a.diffGone, b.diffGone, t)!,
      diffGoneWord: Color.lerp(a.diffGoneWord, b.diffGoneWord, t)!,
    );
  }
}
