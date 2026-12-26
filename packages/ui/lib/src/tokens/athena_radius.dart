/// 圆角刻度，对应 Kettu `theme.css` 的 `--radius-*`（基准 `--radius` 为 6px）。
abstract final class AthenaRadius {
  static const double none = 0;

  /// `--radius-xs`
  static const double xs = 2;

  /// `--radius-sm`
  static const double sm = 4;

  /// `--radius-md`
  static const double md = 5;

  /// `--radius-lg`
  static const double lg = 6;

  /// `--radius-xl`
  static const double xl = 10;

  /// `--radius-card` / `--radius-modal`
  static const double xxl = 12;

  /// `--radius-dialog`
  static const double dialog = 16;

  /// `--radius-pill`
  static const double pill = 9999;
}
