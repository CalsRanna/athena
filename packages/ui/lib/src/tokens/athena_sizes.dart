/// 控件、图标与描边的固定尺寸。
abstract final class AthenaSize {
  /// 控件高度（对齐 Kettu `--control-height-sm/md/lg`）。
  static const double controlSm = 24;
  static const double controlMd = 28;
  static const double controlLg = 36;

  /// 按钮高度（`--button-height`）。
  static const double buttonHeight = 32;

  /// 行高（`--row-height`）。
  static const double rowHeight = 32;

  /// 侧栏会话行高（`--sidebar-row-height`）。
  static const double sidebarRowHeight = 30;

  /// 卡片标题行高（`--card-header`）。
  static const double cardHeaderHeight = 40;

  /// 窗口顶部标题行（`--title-row`）。
  static const double topBarHeight = 44;

  /// 输入框最小高度（`--composer-min`）。
  static const double composerMinHeight = 56;

  /// 会话正文列最大宽度（`--thread-column` + 留白）。
  static const double threadColumnWidth = 744;

  /// 输入框卡片最大宽度。
  static const double composerMaxWidth = 744;

  /// 图标边长（`--icon-size` 默认 16）。
  static const double iconSm = 14;
  static const double iconMd = 16;
  static const double iconLg = 20;
  static const double iconXl = 24;

  /// 状态圆点直径（`--status-dot-size`）。
  static const double statusDot = 6;

  /// 会话侧栏宽度（Kettu `SIDEBAR_WIDTH_DEFAULT`）。
  static const double sidebarWidth = 272;
  static const double sidebarMinWidth = 220;
  static const double sidebarMaxWidth = 400;

  /// 右侧面板宽度。
  static const double diffPanelWidth = 420;
  static const double panelMinWidth = 340;
  static const double panelMaxWidth = 620;

  /// 窗口四周的“桌面”留白（`--sheet-gap`）。
  static const double sheetGap = 8;

  /// macOS 交通灯占位宽度（侧栏顶部留白）。
  static const double trafficLightsWidth = 78;

  /// 描边宽度（`--border-width*`）。
  static const double borderWidth = 1;
  static const double borderWidthStrong = 1.5;
  static const double borderWidthFocus = 1.5;
  static const double hairline = 0.5;
}
