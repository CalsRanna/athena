import 'package:athena_ui/athena_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('placeholder shows the app name and version', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AthenaPlaceholderPage()));

    expect(find.text('Athena'), findsOneWidget);
    expect(find.text('v0.1.0'), findsOneWidget);
  });
}
