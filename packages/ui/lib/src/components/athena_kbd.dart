import 'package:flutter/material.dart';

import '../theme/athena_tokens.dart';
import '../tokens/athena_radius.dart';
import '../tokens/athena_spacing.dart';
import '../tokens/athena_typography.dart';

/// 键盘快捷键提示（如 `⌘K`）。
class AthenaKbd extends StatelessWidget {
  const AthenaKbd({super.key, required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Text(
      label,
      style: AthenaTextStyles.caption.copyWith(
        color: color ?? colors.textTertiary,
        height: 1.2,
        letterSpacing: 0.2,
      ),
    );
  }
}

/// 带边框的键帽样式（用于弹窗、命令面板底部的提示）。
class AthenaKeycap extends StatelessWidget {
  const AthenaKeycap({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AthenaSpacing.xs2,
        vertical: AthenaSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.sm),
        border: Border.all(color: colors.borderDefault, width: 1),
      ),
      child: Text(
        label,
        style: AthenaTextStyles.caption.copyWith(
          color: colors.textSecondary,
          height: 1.15,
        ),
      ),
    );
  }
}
