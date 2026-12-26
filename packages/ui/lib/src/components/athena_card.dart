import 'package:flutter/material.dart';

import '../theme/athena_tokens.dart';
import '../tokens/athena_radius.dart';
import '../tokens/athena_shadows.dart';
import '../tokens/athena_sizes.dart';
import '../tokens/athena_spacing.dart';

/// 卡片容器：表面色、细描边与可选阴影。
class AthenaCard extends StatelessWidget {
  const AthenaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AthenaSpacing.md),
    this.margin,
    this.color,
    this.borderColor,
    this.borderRadius = AthenaRadius.xxl,
    this.elevated = true,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final Color? borderColor;
  final double borderRadius;
  final bool elevated;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(borderRadius);
    final box = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? colors.bgSurface,
        borderRadius: radius,
        border: Border.all(
          color: borderColor ?? colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
        boxShadow: elevated ? AthenaShadows.card(context) : null,
      ),
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      child: child,
    );
    return box;
  }
}
