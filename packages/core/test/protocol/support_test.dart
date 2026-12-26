import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

void main() {
  test('round-trips support and update contracts', () {
    final report = ProblemReportResult.fromJson(
      const ProblemReportResult(
        id: 'r-1',
        path: '/tmp/r-1.md',
        createdAt: 1,
      ).toJson(),
    );
    expect(report.path, '/tmp/r-1.md');
    final create = ProblemReportCreateParams.fromJson(
      const ProblemReportCreateParams(
        title: '崩溃',
        details: '步骤',
        context: {'version': '0.1.0'},
      ).toJson(),
    );
    expect(create.context['version'], '0.1.0');

    final status = UpdateStatus.fromJson(
      const UpdateStatus(
        currentVersion: '0.1.0',
        latestVersion: '0.2.0',
        available: true,
        notes: 'notes',
        url: 'https://example.com',
        error: null,
      ).toJson(),
    );
    expect(status.available, isTrue);
    expect(status.latestVersion, '0.2.0');
  });
}
