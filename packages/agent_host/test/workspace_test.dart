import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

Future<void> _git(Directory dir, List<String> args) async {
  final result = await Process.run('git', ['-C', dir.path, ...args]);
  if (result.exitCode != 0) {
    throw StateError('git ${args.join(' ')} failed: ${result.stderr}');
  }
}

Future<SessionSummary> _createSession(AgentHost host, String projectPath) =>
    host.createSession(
      SessionsCreateParams(agentId: 'fake', projectPath: projectPath),
    );

void main() {
  late Directory workspace;
  late AgentHost host;

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('athena-workspace-');
    host = AgentHost();
  });

  tearDown(() async {
    await host.close();
    if (await workspace.exists()) await workspace.delete(recursive: true);
  });

  test('lists, reads, writes and rejects escaping paths', () async {
    await File('${workspace.path}/readme.md').writeAsString('hello\nworld\n');
    await Directory('${workspace.path}/lib').create();
    await File('${workspace.path}/lib/main.dart')
        .writeAsString('void main() {}\n');
    await Directory('${workspace.path}/.git').create();
    await File('${workspace.path}/binary.bin').writeAsBytes([0, 1, 2, 3]);
    final summary = await _createSession(host, workspace.path);

    final rootFiles = await host.listFiles(
      FilesListParams(sessionId: summary.id),
    );
    expect(rootFiles.map((file) => file.name).toList(), [
      'lib',
      'binary.bin',
      'readme.md',
    ]);
    expect(rootFiles.first.isDirectory, isTrue);
    expect(rootFiles.first.path, 'lib');

    final libFiles = await host.listFiles(
      FilesListParams(sessionId: summary.id, path: 'lib'),
    );
    expect(libFiles.single.path, 'lib/main.dart');

    final read = await host.readFile(
      FilesReadParams(sessionId: summary.id, path: 'readme.md'),
    );
    expect(read.text, 'hello\nworld\n');
    expect(read.truncated, isFalse);

    await host.writeFile(
      FilesWriteParams(
        sessionId: summary.id,
        path: 'notes/todo.txt',
        text: 'ship it',
      ),
    );
    expect(
      await File('${workspace.path}/notes/todo.txt').readAsString(),
      'ship it',
    );

    await expectLater(
      host.readFile(
        FilesReadParams(sessionId: summary.id, path: '../escape.txt'),
      ),
      throwsA(
        isA<HostException>().having(
          (error) => error.code,
          'code',
          PortErrorCode.invalidParams,
        ),
      ),
    );
    await expectLater(
      host.readFile(FilesReadParams(sessionId: summary.id, path: 'binary.bin')),
      throwsA(isA<HostException>()),
    );
  });

  test('searches workspace text files', () async {
    await Directory('${workspace.path}/lib').create();
    await File('${workspace.path}/lib/a.dart')
        .writeAsString('void main() {\n  print("Needle");\n}\n');
    await File('${workspace.path}/other.txt').writeAsString('no match\n');
    final summary = await _createSession(host, workspace.path);

    final matches = await host.searchFiles(
      FilesSearchParams(sessionId: summary.id, query: 'needle'),
    );
    expect(matches, hasLength(1));
    expect(matches.single.path, 'lib/a.dart');
    expect(matches.single.line, 2);
    expect(matches.single.text, contains('Needle'));

    final none = await host.searchFiles(
      FilesSearchParams(
        sessionId: summary.id,
        query: 'needle',
        caseSensitive: true,
      ),
    );
    expect(none, isEmpty);
  });

  test('reports git status, diff and commits', () async {
    final summary = await _createSession(host, workspace.path);
    final before = await host.gitStatus(GitStatusParams(sessionId: summary.id));
    expect(before.isRepo, isFalse);

    await _git(workspace, ['init', '-q']);
    await _git(workspace, ['config', 'user.email', 'athena@example.com']);
    await _git(workspace, ['config', 'user.name', 'Athena']);
    await File('${workspace.path}/a.txt').writeAsString('one\ntwo\n');
    await _git(workspace, ['add', 'a.txt']);
    await _git(workspace, ['commit', '-q', '-m', 'initial']);

    final clean = await host.gitStatus(GitStatusParams(sessionId: summary.id));
    expect(clean.isRepo, isTrue);
    expect(clean.branch, isNotNull);
    expect(clean.changes, isEmpty);
    expect(clean.commits.single.subject, 'initial');

    await File('${workspace.path}/a.txt').writeAsString('one\nchanged\n');
    await File('${workspace.path}/new.txt').writeAsString('fresh\n');

    final dirty = await host.gitStatus(GitStatusParams(sessionId: summary.id));
    final byPath = {for (final change in dirty.changes) change.path: change};
    expect(byPath['a.txt']?.status.trim(), 'M');
    expect(byPath['new.txt']?.status, '??');

    final modified = await host.gitDiff(
      GitDiffParams(sessionId: summary.id, path: 'a.txt'),
    );
    expect(modified.diff, contains('-two'));
    expect(modified.diff, contains('+changed'));

    final untracked = await host.gitDiff(
      GitDiffParams(sessionId: summary.id, path: 'new.txt'),
    );
    expect(untracked.diff, contains('+fresh'));
  });

  test('runs a shell command in the session workspace', () async {
    final summary = await _createSession(host, workspace.path);
    await File('${workspace.path}/marker.txt').writeAsString('here');

    final echo = await host.runTerminal(
      TerminalRunParams(sessionId: summary.id, command: 'echo hello'),
    );
    expect(echo.exitCode, 0);
    expect(echo.output.trim(), 'hello');

    final cat = await host.runTerminal(
      TerminalRunParams(sessionId: summary.id, command: 'cat marker.txt'),
    );
    expect(cat.output, 'here');

    final failed = await host.runTerminal(
      TerminalRunParams(sessionId: summary.id, command: 'exit 3'),
    );
    expect(failed.exitCode, 3);
  });

  test('answers a side question without touching the session thread', () async {
    final summary = await _createSession(host, workspace.path);
    final answer = await host.sideQuestion(
      SideQuestionParams(
        sessionId: summary.id,
        question: 'why is the sky blue',
      ),
    );
    expect(answer.answer, contains('why is the sky blue'));
    expect(host.openSession(summary.id).entries, isEmpty);
  });
}
