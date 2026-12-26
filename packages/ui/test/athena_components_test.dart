import 'package:athena_ui/athena_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('buttons, marks and cards render in both themes', (tester) async {
    for (final theme in [AthenaTheme.light(), AthenaTheme.dark()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                AthenaButton(
                  label: '发送',
                  icon: Icons.arrow_upward_rounded,
                  variant: AthenaButtonVariant.primary,
                  onPressed: () {},
                ),
                const AthenaIconButton(
                  icon: Icons.search_rounded,
                  onPressed: null,
                  tooltip: '搜索',
                ),
                const Row(
                  children: [
                    AthenaBrandMark(size: 20),
                    AthenaAgentMark(agentId: 'claude-code'),
                    AthenaAgentMark(agentId: 'fake'),
                    AthenaAgentMark(agentId: 'pi'),
                  ],
                ),
                const AthenaCard(child: AthenaKeycap(label: '⌘K')),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('发送'), findsOneWidget);
      expect(find.text('⌘K'), findsOneWidget);
    }
  });

  testWidgets('dialog shows title, content and actions', (tester) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AthenaTheme.light(),
        home: Scaffold(
          body: AthenaDialog(
            title: '检查更新',
            subtitle: '当前版本：0.1.0',
            icon: Icons.system_update_alt_rounded,
            onClose: () => closed = true,
            actions: [
              AthenaButton(label: '关闭', onPressed: () => closed = true),
            ],
            children: [AthenaTextField(controller: _noopController)],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('检查更新'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    expect(closed, isTrue);
  });

  testWidgets('segmented control reports selection', (tester) async {
    String selected = 'a';
    await tester.pumpWidget(
      MaterialApp(
        theme: AthenaTheme.light(),
        home: Scaffold(
          body: AthenaSegmented<String>(
            segments: const [
              AthenaSegment(value: 'a', label: 'Alpha'),
              AthenaSegment(value: 'b', label: 'Beta'),
            ],
            selected: selected,
            onSelected: (value) => selected = value,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Beta'));
    await tester.pump();
    expect(selected, 'b');
  });
}

final TextEditingController _noopController = TextEditingController();
