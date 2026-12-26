import 'package:flutter/material.dart';

import '../theme/athena_tokens.dart';
import '../tokens/athena_colors.dart';
import '../tokens/athena_motion.dart';
import '../tokens/athena_radius.dart';
import '../tokens/athena_shadows.dart';
import '../tokens/athena_sizes.dart';
import '../tokens/athena_spacing.dart';
import '../tokens/athena_typography.dart';
import 'athena_kbd.dart';
import 'athena_pressable.dart';

/// 按钮的视觉变体。
enum AthenaButtonVariant {
  /// 品牌橙实心主按钮。
  primary,

  /// 白底描边次按钮。
  secondary,

  /// 无底色，仅悬停时出现浅底。
  ghost,

  /// 浅灰底、无描边。
  subtle,

  /// 危险操作。
  danger,
}

/// 按钮尺寸。
enum AthenaButtonSize { sm, md }

/// 通用按钮：带悬停、按下与键盘焦点反馈。
class AthenaButton extends StatelessWidget {
  const AthenaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AthenaButtonVariant.secondary,
    this.size = AthenaButtonSize.md,
    this.icon,
    this.trailingIcon,
    this.shortcut,
    this.expanded = false,
    this.tooltip,
    this.autofocus = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AthenaButtonVariant variant;
  final AthenaButtonSize size;
  final IconData? icon;
  final IconData? trailingIcon;
  final String? shortcut;
  final bool expanded;
  final String? tooltip;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = onPressed != null;
    final small = size == AthenaButtonSize.sm;
    final height = small ? AthenaSize.controlSm : AthenaSize.buttonHeight;
    final radius = BorderRadius.circular(
      small ? AthenaRadius.row : AthenaRadius.xl,
    );
    final textColor = switch (variant) {
      AthenaButtonVariant.primary => colors.onFill,
      AthenaButtonVariant.danger => colors.onFill,
      AthenaButtonVariant.secondary ||
      AthenaButtonVariant.ghost ||
      AthenaButtonVariant.subtle => colors.textPrimary,
    };
    final baseFill = switch (variant) {
      AthenaButtonVariant.primary => colors.accent,
      AthenaButtonVariant.danger => colors.danger,
      AthenaButtonVariant.secondary => colors.bgSurface,
      AthenaButtonVariant.ghost => AthenaColors.transparent,
      AthenaButtonVariant.subtle => colors.bgSubtle,
    };
    final hoverFill = switch (variant) {
      AthenaButtonVariant.primary => Color.lerp(
        colors.accent,
        colors.onFill,
        0.10,
      )!,
      AthenaButtonVariant.danger => Color.lerp(
        colors.danger,
        colors.onFill,
        0.10,
      )!,
      AthenaButtonVariant.secondary => colors.bgSubtle,
      AthenaButtonVariant.ghost => colors.bgHover,
      AthenaButtonVariant.subtle => colors.bgSelected,
    };
    final pressFill = switch (variant) {
      AthenaButtonVariant.primary => Color.lerp(
        colors.accent,
        colors.scrim,
        0.14,
      )!,
      AthenaButtonVariant.danger => Color.lerp(
        colors.danger,
        colors.scrim,
        0.14,
      )!,
      AthenaButtonVariant.secondary => colors.bgSelected,
      AthenaButtonVariant.ghost => colors.bgSelected,
      AthenaButtonVariant.subtle => colors.bgSelected,
    };
    final hasBorder = variant == AthenaButtonVariant.secondary;
    final textStyle =
        (small ? AthenaTextStyles.captionStrong : AthenaTextStyles.label)
            .copyWith(
              color: enabled ? textColor : colors.textDisabled,
              fontWeight: AthenaFontWeight.medium,
            );
    final iconSize = small ? AthenaSize.iconSm : AthenaSize.iconMd;
    final iconColor = textStyle.color!;
    final button = AthenaPressable(
      enabled: enabled,
      autofocus: autofocus,
      onTap: onPressed,
      borderRadius: radius,
      semanticLabel: label,
      builder: (context, state) {
        final fill = state.pressed
            ? pressFill
            : state.active
            ? hoverFill
            : baseFill;
        return AnimatedContainer(
          duration: AthenaMotion.fast,
          curve: AthenaMotion.standard,
          height: height,
          padding: EdgeInsets.symmetric(
            horizontal: small ? AthenaSpacing.sm2 : AthenaSpacing.md,
          ),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: radius,
            border: hasBorder
                ? Border.all(
                    color: state.active
                        ? colors.borderStrong
                        : colors.borderDefault,
                    width: AthenaSize.borderWidth,
                  )
                : null,
            boxShadow: [
              if (variant == AthenaButtonVariant.primary && enabled)
                ...AthenaShadows.card(context),
              if (state.focused)
                BoxShadow(
                  color: colors.focus.withValues(alpha: 0.35),
                  spreadRadius: 2,
                ),
            ],
          ),
          child: Row(
            mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: iconSize, color: iconColor),
                const SizedBox(width: AthenaSpacing.xs2),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textStyle,
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: AthenaSpacing.xs2),
                Icon(trailingIcon, size: iconSize, color: iconColor),
              ],
              if (shortcut != null) ...[
                const SizedBox(width: AthenaSpacing.sm),
                AthenaKbd(
                  label: shortcut!,
                  color: iconColor.withValues(alpha: 0.8),
                ),
              ],
            ],
          ),
        );
      },
    );
    final sized = expanded
        ? SizedBox(width: double.infinity, child: button)
        : button;
    if (tooltip == null) return sized;
    return Tooltip(message: tooltip!, child: sized);
  }
}
