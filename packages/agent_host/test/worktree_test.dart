import 'dart:async';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

Future<void> _git(List<String> args, String cwd) async {
  final result = await Process.run('git', args, workingDirectory: cwd);
  if (result.exitCode != 0) {
    throw StateError('git ${args.join(' ')} failed: ${result.stderr}');
  }
}

Future<Directory> _gitRepo({bool commit = true}) async {
  final directory = await Directory.systemTemp.createTemp('athena-git-');
  addTearDown(() => directory.delete(recursive: true));
  await _git(['init'], directory.path);
  await _git(['config', 'user.email', 'test@example.com'], directory.path);
  await _git(['config', 'user.name', 'Test'], directory.path);
  await _git(['checkout', '-b', 'main'], directory.path);
  if (commit) {
    await File('${directory.path}/README.md').writeAsString('hello\n');
    await _git(['add', '.'], directory.path);
    await _git(['commit', '-m', 'init'], directory.path);
  }
  return directory;
}

Future<Directory> _tempDir(String prefix) async {
  final directory = await Directory.systemTemp.createTemp(prefix);
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

Future<String> _branchOf(String cwd) async {
  final result = await Process.run('git', [
    'rev-parse',
    '--abbrev-ref',
    'HEAD',
  ], workingDirectory: cwd);
  return (result.stdout as String).trim();
}

class _CwdDriver implements AgentDriver {
  String? lastCwd;

  @override
  String get id => 'cwd-test';

  @override
  String get name => 'CWD Test';

  @override
  String? get executable => null;

  @override
  bool get isAvailable => true;

  @override
  Future<AgentSession> start({
    required String cwd,
    Map<String, String>? environment,
  }) async {
    lastCwd = cwd;
    return _NoopSession();
  }
}

class _NoopSession implements AgentSession {
  @override
  String? get agentSessionId => null;

  @override
  Stream<DriverEvent> runTurn(AgentTurnInput input) => const Stream.empty();

  @override
  Future<void> cancel() async {}

  @override
  Future<void> respondPermission(
    String requestId,
    PermissionAnswer answer,
  ) async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  test('creates an isolated worktree and branch for a git project', () async {
    final repo = await _gitRepo();
    final home = await _tempDir('athena-home-');
    final manager = WorktreeManager(homeDirectory: () => home.path);

    final worktree = await manager.createForSession(
      projectPath: repo.path,
      sessionId: 's1',
    );

    expect(worktree, isNotNull);
    expect(worktree!.path, contains('worktrees'));
    expect(worktree.branch, startsWith('athena/s1-'));
    expect(worktree.base, 'main');
    expect(worktree.state, 'ready');
    expect(File('${worktree.path}/README.md').existsSync(), isTrue);

    expect(await _branchOf(worktree.path), worktree.branch);
    expect(await _branchOf(repo.path), 'main');
  });

  test('returns null for non-git folders and repos without commits', () async {
    final plain = await _tempDir('athena-plain-');
    final unborn = await _gitRepo(commit: false);
    final home = await _tempDir('athena-home-');
    final manager = WorktreeManager(homeDirectory: () => home.path);

    expect(
      await manager.createForSession(projectPath: plain.path, sessionId: 's1'),
      isNull,
    );
    expect(
      await manager.createForSession(projectPath: unborn.path, sessionId: 's2'),
      isNull,
    );
  });

  test('agent host runs the driver inside the session worktree', () async {
    final repo = await _gitRepo();
    final home = await _tempDir('athena-home-');
    final driver = _CwdDriver();
    final host = AgentHost(
      drivers: {'cwd-test': driver},
      worktreeManager: WorktreeManager(homeDirectory: () => home.path),
    );
    addTearDown(host.close);

    final summary = await host.createSession(
      SessionsCreateParams(agentId: 'cwd-test', projectPath: repo.path),
    );
    expect(summary.projectPath, repo.path);
    expect(summary.worktree, isNotNull);
    expect(driver.lastCwd, summary.worktree!.path);
    expect(
      SessionSummary.fromJson(summary.toJson()).worktree?.branch,
      summary.worktree!.branch,
    );

    final scratch = await host.createSession(
      const SessionsCreateParams(agentId: 'cwd-test', projectPath: null),
    );
    expect(scratch.worktree, isNull);
    expect(driver.lastCwd, scratch.projectPath);
  });
}
