import 'package:athena_core/athena_core.dart';
import 'package:flutter/material.dart';

import 'theme/athena_tokens.dart';
import 'tokens/athena_spacing.dart';
import 'tokens/athena_typography.dart';

/// 骨架阶段的占位首页，M0 建立真正的应用外壳后移除。
class AthenaPlaceholderPage extends StatelessWidget {
  const AthenaPlaceholderPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Athena',
              style: AthenaTextStyles.heading.copyWith(
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: AthenaSpacing.sm),
            Text(
              'v$athenaVersion',
              style: AthenaTextStyles.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
