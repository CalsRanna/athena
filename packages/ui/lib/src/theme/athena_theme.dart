import 'package:flutter/material.dart';

import 'athena_tokens.dart';

/// 由设计 token 生成亮/暗两套 Flutter 主题。
abstract final class AthenaTheme {
  static ThemeData light() => _build(AthenaTokens.light, Brightness.light);

  static ThemeData dark() => _build(AthenaTokens.dark, Brightness.dark);

  static ThemeData _build(AthenaTokens tokens, Brightness brightness) {
    final colors = tokens.colors;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: colors.bgApp,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: colors.accent,
        onPrimary: colors.onFill,
        secondary: colors.controlOn,
        onSecondary: colors.onFill,
        error: colors.danger,
        onError: colors.onFill,
        surface: colors.bgSurface,
        onSurface: colors.textPrimary,
      ),
      extensions: [tokens],
    );
  }
}
