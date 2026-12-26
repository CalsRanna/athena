/// 圆角刻度，对应 Kettu `theme.css` 的 `--radius-*`（基准 `--radius` 为 6px）。
abstract final class AthenaRadius {
  static const double none = 0;

  /// `--radius-xs`
  static const double xs = 2;

  /// 3px，行内代码等极小圆角。
  static const double xxs = 3;

  /// `--radius-sm`
  static const double sm = 4;

  /// `--radius-md`
  static const double md = 5;

  /// `--radius-lg`
  static const double lg = 6;

  /// 8px，侧栏行与分段控件轨道（`--sidebar-item-radius`）。
  static const double row = 8;

  /// `--radius-xl` / 按钮与代码块。
  static const double xl = 10;

  /// `--radius-card` / `--radius-modal` / 用户气泡。
  static const double xxl = 12;

  /// `--radius-dialog` / 输入框卡片（16px）。
  static const double dialog = 16;

  /// `--radius-pill`
  static const double pill = 9999;
}
