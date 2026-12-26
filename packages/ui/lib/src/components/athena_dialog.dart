import 'package:flutter/material.dart';

import '../icons/athena_icons.dart';
import '../theme/athena_tokens.dart';
import '../tokens/athena_radius.dart';
import '../tokens/athena_shadows.dart';
import '../tokens/athena_sizes.dart';
import '../tokens/athena_spacing.dart';
import '../tokens/athena_typography.dart';
import 'athena_icon_button.dart';

/// 模态对话框外壳：遮罩、圆角面板、标题栏与底部动作区。
class AthenaDialog extends StatelessWidget {
  const AthenaDialog({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.icon,
    this.onClose,
    this.actions,
    this.maxWidth = 520,
    this.closeTooltip = '关闭',
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onClose;
  final List<Widget> children;
  final List<Widget>? actions;
  final double maxWidth;
  final String closeTooltip;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.dialog);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: ColoredBox(color: colors.scrim),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(AthenaSpacing.xl),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: 640),
                child: GestureDetector(
                  onTap: () {},
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.bgSurface,
                      borderRadius: radius,
                      border: Border.all(
                        color: colors.borderSubtle,
                        width: AthenaSize.borderWidth,
                      ),
                      boxShadow: AthenaShadows.dialog(context),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AthenaSpacing.xl,
                            AthenaSpacing.lg,
                            AthenaSpacing.sm2,
                            AthenaSpacing.sm,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (icon != null) ...[
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: AthenaSpacing.xxs,
                                    right: AthenaSpacing.sm,
                                  ),
                                  child: Icon(
                                    icon,
                                    size: AthenaSize.iconLg,
                                    color: colors.iconDefault,
                                  ),
                                ),
                              ],
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      style: AthenaTextStyles.titleSmall
                                          .copyWith(color: colors.textPrimary),
                                    ),
                                    if (subtitle != null) ...[
                                      const SizedBox(height: AthenaSpacing.xxs),
                                      Text(
                                        subtitle!,
                                        style: AthenaTextStyles.caption
                                            .copyWith(
                                              color: colors.textSecondary,
                                            ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (onClose != null)
                                AthenaIconButton(
                                  icon: AthenaIcons.close,
                                  tooltip: closeTooltip,
                                  onPressed: onClose,
                                ),
                            ],
                          ),
                        ),
                        Container(
                          height: AthenaSize.borderWidth,
                          color: colors.borderSubtle,
                        ),
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(
                              AthenaSpacing.xl,
                              AthenaSpacing.lg,
                              AthenaSpacing.xl,
                              AthenaSpacing.lg,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: children,
                            ),
                          ),
                        ),
                        if (actions != null && actions!.isNotEmpty) ...[
                          Container(
                            height: AthenaSize.borderWidth,
                            color: colors.borderSubtle,
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AthenaSpacing.xl,
                              AthenaSpacing.md,
                              AthenaSpacing.xl,
                              AthenaSpacing.md,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                for (var i = 0; i < actions!.length; i++) ...[
                                  if (i > 0)
                                    const SizedBox(width: AthenaSpacing.sm),
                                  actions![i],
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
