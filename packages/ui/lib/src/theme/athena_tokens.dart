import 'package:flutter/material.dart';

import '../tokens/athena_colors.dart';

/// 随主题变化的 token 集合，通过 [ThemeData.extensions] 注入。
///
/// 不随主题变化的刻度（间距、圆角、字号、动效、尺寸）直接以
/// `AthenaSpacing`、`AthenaRadius` 等静态常量使用。
class AthenaTokens extends ThemeExtension<AthenaTokens> {
  const AthenaTokens({required this.colors});

  final AthenaColors colors;

  static const AthenaTokens light = AthenaTokens(colors: AthenaColors.light);
  static const AthenaTokens dark = AthenaTokens(colors: AthenaColors.dark);

  @override
  AthenaTokens copyWith({AthenaColors? colors}) =>
      AthenaTokens(colors: colors ?? this.colors);

  @override
  AthenaTokens lerp(ThemeExtension<AthenaTokens>? other, double t) {
    if (other is! AthenaTokens) return this;
    return AthenaTokens(colors: AthenaColors.lerp(colors, other.colors, t));
  }
}

/// 在 widget 中读取设计 token。
extension AthenaTokensContext on BuildContext {
  AthenaTokens get tokens =>
      Theme.of(this).extension<AthenaTokens>() ?? AthenaTokens.light;

  AthenaColors get colors => tokens.colors;
}
