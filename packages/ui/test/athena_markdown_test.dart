import 'package:athena_ui/athena_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders headings, inline code and highlighted code blocks', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AthenaTheme.light(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: AthenaMarkdown(
              data:
                  '# 标题\n\n**粗体** 与 `inline`\n\n'
                  '```dart\nvoid main() {\n  print("hi");\n}\n```',
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('标题', findRichText: true), findsWidgets);
    expect(find.textContaining('粗体', findRichText: true), findsWidgets);
    expect(find.textContaining('void main', findRichText: true), findsWidgets);
  });

  testWidgets('re-renders cleanly as streaming markdown grows', (tester) async {
    Widget build(String data) => MaterialApp(
      theme: AthenaTheme.dark(),
      home: Scaffold(
        body: SingleChildScrollView(child: AthenaMarkdown(data: data)),
      ),
    );

    await tester.pumpWidget(build('第一段'));
    expect(find.textContaining('第一段', findRichText: true), findsWidgets);

    await tester.pumpWidget(build('第一段\n\n```\nplain code\n```'));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('plain code', findRichText: true), findsWidgets);
  });

  testWidgets('renders tables and lists without errors', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AthenaTheme.light(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: AthenaMarkdown(
              data: '- 第一项\n- 第二项\n\n| 列 | 值 |\n|---|---|\n| a | 1 |\n',
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('第一项', findRichText: true), findsWidgets);
  });
}
