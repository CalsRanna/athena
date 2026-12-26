import 'package:athena_core/athena_core.dart';
import 'package:flutter/material.dart';

/// 骨架阶段的占位首页，M0 建立真正的应用外壳后移除。
class AthenaPlaceholderPage extends StatelessWidget {
  const AthenaPlaceholderPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Athena', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text('v$athenaVersion'),
          ],
        ),
      ),
    );
  }
}
