/// 控件、图标与描边的固定尺寸。
abstract final class AthenaSize {
  /// 控件高度（对齐 Kettu `--control-height-sm/md/lg`）。
  static const double controlSm = 24;
  static const double controlMd = 28;
  static const double controlLg = 36;

  /// 图标边长（`--icon-size` 默认 16）。
  static const double iconSm = 14;
  static const double iconMd = 16;
  static const double iconLg = 20;
  static const double iconXl = 24;

  /// 会话侧栏宽度。
  static const double sidebarWidth = 240;

  /// 右侧 Diff 审查面板宽度。
  static const double diffPanelWidth = 420;

  /// 描边宽度（`--border-width*`）。
  static const double borderWidth = 1;
  static const double borderWidthStrong = 1.5;
  static const double borderWidthFocus = 1.5;
}
