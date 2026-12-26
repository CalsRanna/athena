import 'package:flutter/material.dart';

import '../theme/athena_tokens.dart';
import '../tokens/athena_colors.dart';
import '../tokens/athena_motion.dart';
import '../tokens/athena_radius.dart';
import '../tokens/athena_shadows.dart';
import '../tokens/athena_sizes.dart';
import '../tokens/athena_spacing.dart';
import '../tokens/athena_typography.dart';
import 'athena_pressable.dart';

class AthenaSegment<T> {
  const AthenaSegment({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// 分段控件：浅灰轨道 + 抬起的高亮滑块（对齐 Kettu 的 segmented control）。
class AthenaSegmented<T> extends StatelessWidget {
  const AthenaSegmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelected,
    this.expanded = true,
  });

  final List<AthenaSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final trackRadius = BorderRadius.circular(AthenaRadius.row);
    final items = <Widget>[];
    for (final segment in segments) {
      final active = segment.value == selected;
      final item = AthenaPressable(
        onTap: () => onSelected(segment.value),
        borderRadius: BorderRadius.circular(AthenaRadius.lg),
        semanticLabel: segment.label,
        builder: (context, state) {
          final style = AthenaTextStyles.captionStrong.copyWith(
            color: active
                ? colors.segmentTextActive
                : state.active
                ? colors.segmentTextActive.withValues(alpha: 0.86)
                : colors.segmentText,
          );
          return AnimatedContainer(
            duration: AthenaMotion.fast,
            curve: AthenaMotion.standard,
            height: AthenaSize.controlSm,
            padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.sm2),
            decoration: BoxDecoration(
              color: active ? colors.segmentThumb : AthenaColors.transparent,
              borderRadius: BorderRadius.circular(AthenaRadius.lg),
              border: active
                  ? Border.all(
                      color: colors.borderSubtle,
                      width: AthenaSize.hairline,
                    )
                  : null,
              boxShadow: active ? AthenaShadows.raised(context) : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (segment.icon != null) ...[
                  Icon(
                    segment.icon,
                    size: AthenaSize.iconSm,
                    color: active ? colors.textPrimary : colors.iconDefault,
                  ),
                  const SizedBox(width: AthenaSpacing.xs2),
                ],
                Text(segment.label, style: style),
              ],
            ),
          );
        },
      );
      items.add(
        expanded
            ? Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AthenaSpacing.xxs),
                  child: item,
                ),
              )
            : Padding(
                padding: const EdgeInsets.all(AthenaSpacing.xxs),
                child: item,
              ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: colors.segmentTrack,
        borderRadius: trackRadius,
      ),
      child: Row(
        mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
        children: items,
      ),
    );
  }
}

/// 横向滚动的标签页栏（右侧面板顶部）。
class AthenaTabBar<T> extends StatelessWidget {
  const AthenaTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    this.tabKeyBuilder,
  });

  final List<AthenaSegment<T>> tabs;
  final T selected;
  final ValueChanged<T> onSelected;
  final Key? Function(T value)? tabKeyBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.sm2),
      child: Row(
        children: [
          for (final tab in tabs)
            Padding(
              padding: const EdgeInsets.only(right: AthenaSpacing.xxs),
              child: Builder(
                builder: (context) {
                  final active = tab.value == selected;
                  return AthenaPressable(
                    key: tabKeyBuilder?.call(tab.value),
                    onTap: () => onSelected(tab.value),
                    borderRadius: BorderRadius.circular(AthenaRadius.lg),
                    semanticLabel: tab.label,
                    builder: (context, state) {
                      return AnimatedContainer(
                        duration: AthenaMotion.fast,
                        curve: AthenaMotion.standard,
                        height: AthenaSize.controlMd,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AthenaSpacing.sm2,
                        ),
                        decoration: BoxDecoration(
                          color: active
                              ? colors.bgSelected
                              : state.active
                              ? colors.bgHover
                              : AthenaColors.transparent,
                          borderRadius: BorderRadius.circular(AthenaRadius.lg),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (tab.icon != null) ...[
                              Icon(
                                tab.icon,
                                size: AthenaSize.iconSm,
                                color: active
                                    ? colors.textPrimary
                                    : colors.iconDefault,
                              ),
                              const SizedBox(width: AthenaSpacing.xs2),
                            ],
                            Text(
                              tab.label,
                              style: AthenaTextStyles.captionStrong.copyWith(
                                color: active
                                    ? colors.textPrimary
                                    : colors.textSecondary,
                                fontWeight: active
                                    ? AthenaFontWeight.semibold
                                    : AthenaFontWeight.medium,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
