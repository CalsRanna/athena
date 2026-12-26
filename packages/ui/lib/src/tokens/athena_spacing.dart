/// 间距刻度，4px 栅格，对齐 Kettu `--space-1` 至 `--space-6`。
abstract final class AthenaSpacing {
  static const double none = 0;

  /// `--space-1` / 4px
  static const double xs = 4;

  /// `--space-2` / 8px
  static const double sm = 8;

  /// `--space-3` / 12px
  static const double md = 12;

  /// `--space-4` / 16px
  static const double lg = 16;

  /// `--space-5` / 20px
  static const double xl = 20;

  /// `--space-6` / 24px
  static const double xxl = 24;

  /// 24px 之外的下一档。
  static const double xxxl = 32;
}
