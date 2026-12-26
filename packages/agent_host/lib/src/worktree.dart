import 'dart:io';

import 'package:athena_core/athena_core.dart';

/// 会话的 Git worktree 管理：在 `<athenaHome>/worktrees/` 下创建独立工作树与分支。
class WorktreeManager {
  WorktreeManager({String Function()? homeDirectory})
    : _homeDirectory = homeDirectory ?? _defaultAthenaHome;

  final String Function() _homeDirectory;

  /// 为 [projectPath] 创建会话 worktree；不是 Git 仓库或无法创建时返回 null。
  Future<SessionWorktree?> createForSession({
    required String projectPath,
    required String sessionId,
  }) async {
    try {
      final repoRoot = await _git([
        '-C',
        projectPath,
        'rev-parse',
        '--show-toplevel',
      ]);
      if (repoRoot == null || repoRoot.trim().isEmpty) return null;
      final root = repoRoot.trim();
      final head = await _git(['-C', root, 'rev-parse', '--verify', 'HEAD']);
      if (head == null || head.trim().isEmpty) return null;
      final base =
          (await _git(['-C', root, 'rev-parse', '--abbrev-ref', 'HEAD']))
              ?.trim() ??
          'HEAD';
      final suffix = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
      final name = '${_sanitize(sessionId)}-$suffix';
      final branch = 'athena/$name';
      final parent = Directory(
        '${_homeDirectory()}${Platform.pathSeparator}worktrees',
      );
      await parent.create(recursive: true);
      final worktreePath = '${parent.path}${Platform.pathSeparator}$name';
      final added = await _runGit([
        '-C',
        root,
        'worktree',
        'add',
        '-b',
        branch,
        worktreePath,
        'HEAD',
      ]);
      if (added == null || added.exitCode != 0) return null;
      return SessionWorktree(
        path: worktreePath,
        branch: branch,
        base: base,
        baseOid: head.trim(),
      );
    } on Object {
      return null;
    }
  }

  Future<String?> _git(List<String> args) async {
    final result = await _runGit(args);
    if (result == null || result.exitCode != 0) return null;
    return result.stdout as String;
  }

  Future<ProcessResult?> _runGit(List<String> args) async {
    try {
      return await Process.run('git', args, runInShell: false);
    } on Object {
      return null;
    }
  }

  String _sanitize(String value) =>
      value.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '-');
}

String _defaultAthenaHome() {
  final override = Platform.environment['ATHENA_HOME'];
  if (override != null && override.trim().isNotEmpty) return override;
  final home =
      Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'] ??
      Directory.current.path;
  return '$home${Platform.pathSeparator}.athena';
}
