import 'package:flutter/material.dart';

import '../theme/athena_tokens.dart';
import '../tokens/athena_colors.dart';
import '../tokens/athena_motion.dart';
import '../tokens/athena_radius.dart';
import '../tokens/athena_sizes.dart';
import 'athena_pressable.dart';

/// 方形图标按钮：悬停时出现浅灰底，选中时保持底色。
class AthenaIconButton extends StatelessWidget {
  const AthenaIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = AthenaSize.controlMd,
    this.iconSize = AthenaSize.iconMd,
    this.selected = false,
    this.color,
    this.selectedColor,
    this.enabled = true,
    this.borderRadius,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;
  final bool selected;
  final Color? color;
  final Color? selectedColor;
  final bool enabled;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(borderRadius ?? AthenaRadius.row);
    final active = enabled && onPressed != null;
    final normalColor = color ?? colors.iconDefault;
    final button = AthenaPressable(
      enabled: active,
      onTap: onPressed,
      borderRadius: radius,
      semanticLabel: tooltip,
      builder: (context, state) {
        final background = state.pressed
            ? colors.bgSelected
            : state.active
            ? colors.bgHover
            : selected
            ? colors.bgSelected
            : AthenaColors.transparent;
        return AnimatedContainer(
          duration: AthenaMotion.fast,
          curve: AthenaMotion.standard,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: background,
            borderRadius: radius,
            boxShadow: state.focused
                ? [
                    BoxShadow(
                      color: colors.focus.withValues(alpha: 0.35),
                      spreadRadius: 2,
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Icon(
              icon,
              size: iconSize,
              color: !active
                  ? colors.textDisabled
                  : selected
                  ? selectedColor ?? colors.textPrimary
                  : state.active
                  ? colors.textPrimary
                  : normalColor,
            ),
          ),
        );
      },
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}
