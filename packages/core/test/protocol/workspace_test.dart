import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

void main() {
  test('round-trips workspace contract params and results', () {
    final list = FilesListParams.fromJson(
      const FilesListParams(sessionId: 's1', path: 'lib').toJson(),
    );
    expect(list.path, 'lib');

    final file = WorkspaceFile.fromJson(
      const WorkspaceFile(
        name: 'main.dart',
        path: 'lib/main.dart',
        isDirectory: false,
      ).toJson(),
    );
    expect(file.path, 'lib/main.dart');
    expect(file.isDirectory, isFalse);

    final read = FileReadResult.fromJson(
      const FileReadResult(path: 'a.txt', text: 'hi', truncated: true).toJson(),
    );
    expect(read.truncated, isTrue);

    final match = FileSearchMatch.fromJson(
      const FileSearchMatch(path: 'a.txt', line: 3, text: 'needle').toJson(),
    );
    expect(match.line, 3);

    final status = GitStatusResult.fromJson(
      const GitStatusResult(
        isRepo: true,
        branch: 'main',
        changes: [GitChange(path: 'a.txt', status: ' M')],
        commits: [
          GitCommit(hash: 'abc', author: 'Cals', subject: 'init', at: 1),
        ],
      ).toJson(),
    );
    expect(status.changes.single.status, ' M');
    expect(status.commits.single.subject, 'init');

    final diff = GitDiffParams.fromJson(
      const GitDiffParams(
        sessionId: 's1',
        path: 'a.txt',
        staged: true,
      ).toJson(),
    );
    expect(diff.staged, isTrue);
    expect(
      GitDiffResult.fromJson(const GitDiffResult(diff: '+x').toJson()).diff,
      '+x',
    );

    final pr = PullRequestInfo.fromJson(
      const PullRequestInfo(
        number: 7,
        title: 'PR',
        url: 'https://example.com',
        state: 'OPEN',
      ).toJson(),
    );
    expect(pr.number, 7);

    final terminal = TerminalRunResult.fromJson(
      const TerminalRunResult(exitCode: 0, output: 'ok').toJson(),
    );
    expect(terminal.output, 'ok');

    final side = SideQuestionParams.fromJson(
      const SideQuestionParams(sessionId: 's1', question: 'why').toJson(),
    );
    expect(side.question, 'why');
    expect(
      SideQuestionResult.fromJson(
        const SideQuestionResult(answer: 'because').toJson(),
      ).answer,
      'because',
    );
  });
}
