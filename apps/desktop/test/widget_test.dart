import 'package:athena_desktop/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('app boots to the placeholder page', (tester) async {
    await tester.pumpWidget(const AthenaApp());

    expect(find.text('Athena'), findsOneWidget);
  });
}
