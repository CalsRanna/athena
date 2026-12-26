import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

void main() {
  test('exposes the workspace version', () {
    expect(athenaVersion, '0.1.0');
  });
}
