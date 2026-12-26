import 'package:athena_ui/athena_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('inserts thin spaces between CJK and Latin or digits', () {
    expect(athenaTypesetMixedScript('使用Flutter开发'), '使用\u2009Flutter\u2009开发');
    expect(athenaTypesetMixedScript('第3页'), '第\u20093\u2009页');
    expect(athenaTypesetMixedScript('已连接 daemon'), '已连接 daemon');
    expect(athenaTypesetMixedScript('纯中文'), '纯中文');
  });

  test('markdown typesetting leaves code untouched', () {
    const markdown = '中文code\n\n`中文code`\n\n```dart\n中文code\n```';
    final result = athenaTypesetMarkdown(markdown);
    expect(result, contains('中文\u2009code'));
    expect(result, contains('`中文code`'));
    expect(result, contains('```dart\n中文code\n```'));
  });

  test('numeric styles use tabular figures', () {
    expect(AthenaTextStyles.numeric.fontFeatures, isNotEmpty);
    expect(AthenaTextStyles.numericSmall.fontFeatures, isNotEmpty);
    expect(AthenaTextStyles.numericMicro.fontFeatures, isNotEmpty);
    expect(AthenaTextStyles.numericTitle.fontFeatures, isNotEmpty);
  });
}
