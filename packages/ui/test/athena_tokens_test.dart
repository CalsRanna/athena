import 'package:athena_ui/athena_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('light theme exposes light token colors', () {
    final tokens = AthenaTheme.light().extension<AthenaTokens>();
    expect(tokens, isNotNull);
    expect(tokens!.colors.bgApp, AthenaColors.light.bgApp);
  });

  test('dark theme exposes dark token colors', () {
    final tokens = AthenaTheme.dark().extension<AthenaTokens>()!;
    expect(tokens.colors.bgApp, AthenaColors.dark.bgApp);
    expect(tokens.colors.textPrimary, AthenaColors.dark.textPrimary);
  });

  testWidgets('context.colors reads tokens from the theme', (tester) async {
    late AthenaColors colors;
    await tester.pumpWidget(
      MaterialApp(
        theme: AthenaTheme.dark(),
        home: Builder(
          builder: (context) {
            colors = context.colors;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(colors.bgSidebar, AthenaColors.dark.bgSidebar);
  });
}
