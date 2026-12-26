import 'dart:ui' show Color;

/// 语义色板，亮/暗各一份。
///
/// 数值取自 Kettu `src/renderer/src/styles/tokens.css`（亮色 `:root`，
/// 暗色 `[data-theme='dark']`）。这是唯一允许出现颜色字面量的文件之一。
class AthenaColors {
  const AthenaColors({
    required this.bgApp,
    required this.bgSidebar,
    required this.bgSurface,
    required this.bgSubtle,
    required this.bgRaised,
    required this.bgHover,
    required this.bgSelected,
    required this.bgCodeInline,
    required this.codeInline,
    required this.bgCodeBlock,
    required this.bubbleBg,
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
    required this.attentionDot,
    required this.attentionSoft,
    required this.controlOn,
    required this.focus,
    required this.selection,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.info,
    required this.infoSoft,
    required this.danger,
    required this.dangerSoft,
    required this.dangerBorder,
    required this.onFill,
    required this.scrim,
    required this.scrollbarThumb,
    required this.tooltipBg,
    required this.tooltipFg,
    required this.tooltipBorder,
    required this.segmentTrack,
    required this.segmentThumb,
    required this.segmentText,
    required this.segmentTextActive,
    required this.composerBg,
    required this.composerTrayBg,
    required this.composerBorder,
    required this.statusLive,
    required this.stopBg,
    required this.stopFg,
    required this.agentTeal,
    required this.agentViolet,
    required this.agentAmber,
    required this.agentRose,
    required this.agentGreen,
    required this.agentSlate,
    required this.projectRed,
    required this.projectOrange,
    required this.projectYellow,
    required this.projectGreen,
    required this.projectBlue,
    required this.projectPurple,
    required this.projectPink,
    required this.projectSlate,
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

  /// 透明色 token（避免在 UI 代码中使用 `Colors.transparent`）。
  static const Color transparent = Color(0x00000000);

  // 背景
  final Color bgApp;
  final Color bgSidebar;
  final Color bgSurface;
  final Color bgSubtle;
  final Color bgRaised;
  final Color bgHover;
  final Color bgSelected;
  final Color bgCodeInline;
  final Color codeInline;
  final Color bgCodeBlock;

  /// 用户消息气泡底色。
  final Color bubbleBg;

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
  final Color attentionDot;
  final Color attentionSoft;

  /// 选中控件的实心色。
  final Color controlOn;

  /// 焦点描边色（Kettu `--focus`）。
  final Color focus;

  /// 文本选区底色（Kettu `--selection`）。
  final Color selection;

  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color info;
  final Color infoSoft;
  final Color danger;
  final Color dangerSoft;
  final Color dangerBorder;

  /// 实心填充上的文字。
  final Color onFill;

  /// 模态遮罩。
  final Color scrim;

  /// 滚动条滑块色。
  final Color scrollbarThumb;

  // 浮层与控件
  final Color tooltipBg;
  final Color tooltipFg;
  final Color tooltipBorder;

  /// 分段控件轨道、滑块与文字。
  final Color segmentTrack;
  final Color segmentThumb;
  final Color segmentText;
  final Color segmentTextActive;

  /// 输入框卡片。
  final Color composerBg;
  final Color composerTrayBg;
  final Color composerBorder;

  /// 运行状态圆点（Kettu `--status-dot-live`）。
  final Color statusLive;

  /// 停止按钮的实心底色与图标色。
  final Color stopBg;
  final Color stopFg;

  // Agent 标记色
  final Color agentTeal;
  final Color agentViolet;
  final Color agentAmber;
  final Color agentRose;
  final Color agentGreen;
  final Color agentSlate;

  // 项目图标预设色
  final Color projectRed;
  final Color projectOrange;
  final Color projectYellow;
  final Color projectGreen;
  final Color projectBlue;
  final Color projectPurple;
  final Color projectPink;
  final Color projectSlate;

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
    bgCodeInline: Color.fromRGBO(242, 88, 27, 0.10),
    codeInline: Color(0xFFA8431C),
    bgCodeBlock: Color(0xFFF5F5F7),
    bubbleBg: Color.fromRGBO(0, 0, 0, 0.055),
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
    attentionDot: Color(0xFFFA5615),
    attentionSoft: Color.fromRGBO(242, 88, 27, 0.08),
    controlOn: Color(0xFF0060E2),
    focus: Color(0xFF0060E2),
    selection: Color.fromRGBO(242, 88, 27, 0.18),
    success: Color(0xFF2E7550),
    successSoft: Color(0xFFEAF1ED),
    warning: Color(0xFF936600),
    warningSoft: Color(0xFFF9F6F0),
    info: Color(0xFF48525F),
    infoSoft: Color(0xFFF4F5F5),
    danger: Color(0xFFAC3B2D),
    dangerSoft: Color(0xFFFAF3F2),
    dangerBorder: Color(0xFFF0DCD9),
    onFill: Color(0xFFFFFFFF),
    scrim: Color.fromRGBO(16, 22, 30, 0.30),
    scrollbarThumb: Color.fromRGBO(0, 0, 0, 0.22),
    tooltipBg: Color(0xFF1F1F1F),
    tooltipFg: Color(0xFFFFFFFF),
    tooltipBorder: Color(0x00000000),
    segmentTrack: Color.fromRGBO(0, 0, 0, 0.055),
    segmentThumb: Color(0xFFFFFFFF),
    segmentText: Color.fromRGBO(0, 0, 0, 0.60),
    segmentTextActive: Color.fromRGBO(0, 0, 0, 0.92),
    composerBg: Color(0xFFFFFFFF),
    composerTrayBg: Color(0xFFF5F5F5),
    composerBorder: Color.fromRGBO(0, 0, 0, 0.06),
    statusLive: Color(0xFF22A06B),
    stopBg: Color(0xFF1B1B1D),
    stopFg: Color(0xFFFFFFFF),
    agentTeal: Color(0xFF2F8F83),
    agentViolet: Color(0xFF7A5CC0),
    agentAmber: Color(0xFFB07A12),
    agentRose: Color(0xFFC0466C),
    agentGreen: Color(0xFF4B8A39),
    agentSlate: Color(0xFF66707E),
    projectRed: Color(0xFFCF4237),
    projectOrange: Color(0xFFD45E16),
    projectYellow: Color(0xFFB07908),
    projectGreen: Color(0xFF2A854E),
    projectBlue: Color(0xFF246FD1),
    projectPurple: Color(0xFF7A56C4),
    projectPink: Color(0xFFC44474),
    projectSlate: Color(0xFF626D7C),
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
    bgCodeInline: Color.fromRGBO(255, 106, 43, 0.14),
    codeInline: Color(0xFFF2A27C),
    bgCodeBlock: Color(0xFF1B1B1F),
    bubbleBg: Color.fromRGBO(255, 255, 255, 0.075),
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
    attentionDot: Color(0xFFFA6E28),
    attentionSoft: Color.fromRGBO(251, 138, 85, 0.14),
    controlOn: Color(0xFF5B9AFF),
    focus: Color(0xFF5B9AFF),
    selection: Color.fromRGBO(255, 106, 43, 0.24),
    success: Color(0xFF6FBF8F),
    successSoft: Color(0xFF1E2A2D),
    warning: Color(0xFFD9B463),
    warningSoft: Color(0xFF272B2D),
    info: Color(0xFFAEB6C1),
    infoSoft: Color(0xFF252B33),
    danger: Color(0xFFEA8A7D),
    dangerSoft: Color(0xFF28282F),
    dangerBorder: Color(0xFF413539),
    onFill: Color(0xFFFFFFFF),
    scrim: Color.fromRGBO(0, 0, 0, 0.50),
    scrollbarThumb: Color.fromRGBO(255, 255, 255, 0.26),
    tooltipBg: Color(0xFF2A2A2D),
    tooltipFg: Color(0xFFF4F4F5),
    tooltipBorder: Color.fromRGBO(255, 255, 255, 0.12),
    segmentTrack: Color.fromRGBO(255, 255, 255, 0.08),
    segmentThumb: Color(0xFF2A2A2D),
    segmentText: Color.fromRGBO(255, 255, 255, 0.60),
    segmentTextActive: Color.fromRGBO(255, 255, 255, 0.92),
    composerBg: Color(0xFF1E1E21),
    composerTrayBg: Color(0xFF18181B),
    composerBorder: Color.fromRGBO(255, 255, 255, 0.08),
    statusLive: Color(0xFF3FBF86),
    stopBg: Color(0xFFE8E8EA),
    stopFg: Color(0xFF1A1A1D),
    agentTeal: Color(0xFF45A99A),
    agentViolet: Color(0xFF9A80DC),
    agentAmber: Color(0xFFD29A32),
    agentRose: Color(0xFFDA6489),
    agentGreen: Color(0xFF6AAC55),
    agentSlate: Color(0xFF8D96A4),
    projectRed: Color(0xFFF07B72),
    projectOrange: Color(0xFFF5904C),
    projectYellow: Color(0xFFE6B84C),
    projectGreen: Color(0xFF5CC185),
    projectBlue: Color(0xFF68A6F8),
    projectPurple: Color(0xFFA98BE8),
    projectPink: Color(0xFFEB7CA4),
    projectSlate: Color(0xFF9AA4B2),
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
    Color c(Color x, Color y) => Color.lerp(x, y, t)!;
    return AthenaColors(
      bgApp: c(a.bgApp, b.bgApp),
      bgSidebar: c(a.bgSidebar, b.bgSidebar),
      bgSurface: c(a.bgSurface, b.bgSurface),
      bgSubtle: c(a.bgSubtle, b.bgSubtle),
      bgRaised: c(a.bgRaised, b.bgRaised),
      bgHover: c(a.bgHover, b.bgHover),
      bgSelected: c(a.bgSelected, b.bgSelected),
      bgCodeInline: c(a.bgCodeInline, b.bgCodeInline),
      codeInline: c(a.codeInline, b.codeInline),
      bgCodeBlock: c(a.bgCodeBlock, b.bgCodeBlock),
      bubbleBg: c(a.bubbleBg, b.bubbleBg),
      borderSubtle: c(a.borderSubtle, b.borderSubtle),
      borderDefault: c(a.borderDefault, b.borderDefault),
      borderStrong: c(a.borderStrong, b.borderStrong),
      textPrimary: c(a.textPrimary, b.textPrimary),
      textSecondary: c(a.textSecondary, b.textSecondary),
      textTertiary: c(a.textTertiary, b.textTertiary),
      textPlaceholder: c(a.textPlaceholder, b.textPlaceholder),
      textDisabled: c(a.textDisabled, b.textDisabled),
      iconDefault: c(a.iconDefault, b.iconDefault),
      syntaxKeyword: c(a.syntaxKeyword, b.syntaxKeyword),
      syntaxString: c(a.syntaxString, b.syntaxString),
      syntaxNumber: c(a.syntaxNumber, b.syntaxNumber),
      syntaxFunction: c(a.syntaxFunction, b.syntaxFunction),
      syntaxType: c(a.syntaxType, b.syntaxType),
      syntaxComment: c(a.syntaxComment, b.syntaxComment),
      accent: c(a.accent, b.accent),
      attention: c(a.attention, b.attention),
      attentionDot: c(a.attentionDot, b.attentionDot),
      attentionSoft: c(a.attentionSoft, b.attentionSoft),
      controlOn: c(a.controlOn, b.controlOn),
      focus: c(a.focus, b.focus),
      selection: c(a.selection, b.selection),
      success: c(a.success, b.success),
      successSoft: c(a.successSoft, b.successSoft),
      warning: c(a.warning, b.warning),
      warningSoft: c(a.warningSoft, b.warningSoft),
      info: c(a.info, b.info),
      infoSoft: c(a.infoSoft, b.infoSoft),
      danger: c(a.danger, b.danger),
      dangerSoft: c(a.dangerSoft, b.dangerSoft),
      dangerBorder: c(a.dangerBorder, b.dangerBorder),
      onFill: c(a.onFill, b.onFill),
      scrim: c(a.scrim, b.scrim),
      scrollbarThumb: c(a.scrollbarThumb, b.scrollbarThumb),
      tooltipBg: c(a.tooltipBg, b.tooltipBg),
      tooltipFg: c(a.tooltipFg, b.tooltipFg),
      tooltipBorder: c(a.tooltipBorder, b.tooltipBorder),
      segmentTrack: c(a.segmentTrack, b.segmentTrack),
      segmentThumb: c(a.segmentThumb, b.segmentThumb),
      segmentText: c(a.segmentText, b.segmentText),
      segmentTextActive: c(a.segmentTextActive, b.segmentTextActive),
      composerBg: c(a.composerBg, b.composerBg),
      composerTrayBg: c(a.composerTrayBg, b.composerTrayBg),
      composerBorder: c(a.composerBorder, b.composerBorder),
      statusLive: c(a.statusLive, b.statusLive),
      stopBg: c(a.stopBg, b.stopBg),
      stopFg: c(a.stopFg, b.stopFg),
      agentTeal: c(a.agentTeal, b.agentTeal),
      agentViolet: c(a.agentViolet, b.agentViolet),
      agentAmber: c(a.agentAmber, b.agentAmber),
      agentRose: c(a.agentRose, b.agentRose),
      agentGreen: c(a.agentGreen, b.agentGreen),
      agentSlate: c(a.agentSlate, b.agentSlate),
      projectRed: c(a.projectRed, b.projectRed),
      projectOrange: c(a.projectOrange, b.projectOrange),
      projectYellow: c(a.projectYellow, b.projectYellow),
      projectGreen: c(a.projectGreen, b.projectGreen),
      projectBlue: c(a.projectBlue, b.projectBlue),
      projectPurple: c(a.projectPurple, b.projectPurple),
      projectPink: c(a.projectPink, b.projectPink),
      projectSlate: c(a.projectSlate, b.projectSlate),
      diffAdd: c(a.diffAdd, b.diffAdd),
      diffAddWord: c(a.diffAddWord, b.diffAddWord),
      diffDel: c(a.diffDel, b.diffDel),
      diffDelWord: c(a.diffDelWord, b.diffDelWord),
      diffMod: c(a.diffMod, b.diffMod),
      diffModWord: c(a.diffModWord, b.diffModWord),
      diffModAccent: c(a.diffModAccent, b.diffModAccent),
      diffGone: c(a.diffGone, b.diffGone),
      diffGoneWord: c(a.diffGoneWord, b.diffGoneWord),
    );
  }
}
