import 'package:flutter/material.dart';

import '../tokens/athena_colors.dart';
import '../tokens/athena_motion.dart';
import '../tokens/athena_radius.dart';
import '../tokens/athena_sizes.dart';
import '../tokens/athena_spacing.dart';
import '../tokens/athena_typography.dart';
import 'athena_tokens.dart';

/// 由设计 token 生成亮/暗两套 Flutter 主题。
abstract final class AthenaTheme {
  static ThemeData light() => _build(AthenaTokens.light, Brightness.light);

  static ThemeData dark() => _build(AthenaTokens.dark, Brightness.dark);

  static ThemeData _build(AthenaTokens tokens, Brightness brightness) {
    final colors = tokens.colors;
    final textTheme = TextTheme(
      displayLarge: AthenaTextStyles.heading.copyWith(
        color: colors.textPrimary,
      ),
      headlineMedium: AthenaTextStyles.title.copyWith(
        color: colors.textPrimary,
      ),
      titleMedium: AthenaTextStyles.titleSmall.copyWith(
        color: colors.textPrimary,
      ),
      titleSmall: AthenaTextStyles.label.copyWith(color: colors.textPrimary),
      bodyLarge: AthenaTextStyles.body.copyWith(color: colors.textPrimary),
      bodyMedium: AthenaTextStyles.ui.copyWith(color: colors.textPrimary),
      bodySmall: AthenaTextStyles.caption.copyWith(color: colors.textSecondary),
      labelLarge: AthenaTextStyles.label.copyWith(color: colors.textPrimary),
      labelMedium: AthenaTextStyles.captionStrong.copyWith(
        color: colors.textPrimary,
      ),
      labelSmall: AthenaTextStyles.micro.copyWith(color: colors.textTertiary),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: AthenaFontFamily.sans,
      scaffoldBackgroundColor: colors.bgApp,
      canvasColor: colors.bgApp,
      cardColor: colors.bgSurface,
      dividerColor: colors.borderSubtle,
      splashFactory: NoSplash.splashFactory,
      highlightColor: AthenaColors.transparent,
      hoverColor: colors.bgHover,
      focusColor: colors.bgHover,
      disabledColor: colors.textDisabled,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
        surfaceContainerLowest: colors.bgApp,
        surfaceContainerLow: colors.bgSidebar,
        surfaceContainer: colors.bgSubtle,
        surfaceContainerHigh: colors.bgSubtle,
        surfaceContainerHighest: colors.bgSubtle,
        outline: colors.borderDefault,
        outlineVariant: colors.borderSubtle,
        onSurfaceVariant: colors.textSecondary,
      ),
      textTheme: textTheme,
      iconTheme: IconThemeData(
        color: colors.iconDefault,
        size: AthenaSize.iconMd,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: AthenaMotion.tooltipWait,
        decoration: BoxDecoration(
          color: colors.tooltipBg,
          borderRadius: BorderRadius.circular(AthenaRadius.row),
          border: Border.all(
            color: colors.tooltipBorder,
            width: AthenaSize.hairline,
          ),
        ),
        textStyle: AthenaTextStyles.captionStrong.copyWith(
          color: colors.tooltipFg,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AthenaSpacing.sm,
          vertical: AthenaSpacing.xs,
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(AthenaRadius.pill),
        crossAxisMargin: 2,
        mainAxisMargin: 2,
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.dragged) ||
              states.contains(WidgetState.hovered)) {
            return colors.scrollbarThumb.withValues(alpha: 0.9);
          }
          return colors.scrollbarThumb.withValues(alpha: 0.55);
        }),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.focus,
        selectionColor: colors.selection,
        selectionHandleColor: colors.focus,
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: colors.bgSurface,
        hintStyle: AthenaTextStyles.body.copyWith(
          color: colors.textPlaceholder,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AthenaSpacing.md,
          vertical: AthenaSpacing.sm2,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AthenaRadius.xl),
          borderSide: BorderSide(
            color: colors.borderDefault,
            width: AthenaSize.borderWidth,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AthenaRadius.xl),
          borderSide: BorderSide(
            color: colors.focus,
            width: AthenaSize.borderWidthFocus,
          ),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AthenaRadius.xl),
          borderSide: BorderSide(
            color: colors.borderDefault,
            width: AthenaSize.borderWidth,
          ),
        ),
      ),
      extensions: [tokens],
    );
  }
}
