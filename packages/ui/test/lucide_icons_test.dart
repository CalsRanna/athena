import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 界面图标全部来自 Lucide：UI 代码里不应再出现 Material Icons 引用。
void main() {
  test('UI code references only Lucide-backed icons', () {
    final roots = [Directory('lib'), Directory('../../apps/desktop/lib/ui')];
    final offenders = <String>[];
    final materialIcons = RegExp(r'\bIcons\.');
    for (final root in roots) {
      if (!root.existsSync()) continue;
      for (final entity in root.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final sanitized = lines[i]
              .replaceAll('AthenaIcons.', '')
              .replaceAll('LucideIcons.', '');
          if (materialIcons.hasMatch(sanitized)) {
            offenders.add('${entity.path}:${i + 1}');
          }
        }
      }
    }
    expect(offenders, isEmpty, reason: 'Use AthenaIcons (Lucide) instead.');
  });
}
