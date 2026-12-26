import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

import 'workspace_files.dart';

Future<ProcessResult> _run(
  String executable,
  List<String> args, {
  String? workingDirectory,
}) async {
  try {
    return await Process.run(
      executable,
      args,
      workingDirectory: workingDirectory,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
  } on ProcessException {
    return ProcessResult(-1, -1, '', '无法运行 $executable');
  }
}

Future<ProcessResult> _git(String root, List<String> args) =>
    _run('git', ['-C', root, ...args]);

Future<GitStatusResult> gitWorkspaceStatus(String root) async {
  final inside = await _git(root, ['rev-parse', '--is-inside-work-tree']);
  if (inside.exitCode != 0 || '${inside.stdout}'.trim() != 'true') {
    return const GitStatusResult(isRepo: false);
  }
  final branchResult = await _git(root, ['rev-parse', '--abbrev-ref', 'HEAD']);
  final branch = branchResult.exitCode == 0
      ? '${branchResult.stdout}'.trim()
      : null;
  final statusResult = await _git(root, [
    'status',
    '--porcelain=v1',
    '--untracked-files=all',
  ]);
  final changes = <GitChange>[];
  for (final rawLine in const LineSplitter().convert(
    '${statusResult.stdout}',
  )) {
    final line = rawLine.replaceAll('\r', '');
    if (line.length < 4) continue;
    final code = line.substring(0, 2);
    var path = line.substring(3);
    final arrow = path.indexOf(' -> ');
    if (arrow >= 0) path = path.substring(arrow + 4);
    changes.add(GitChange(path: _unquote(path), status: code));
  }
  final logResult = await _git(root, [
    'log',
    '-n',
    '10',
    '--pretty=format:%h%x09%an%x09%at%x09%s',
  ]);
  final commits = <GitCommit>[];
  if (logResult.exitCode == 0) {
    for (final line in const LineSplitter().convert('${logResult.stdout}')) {
      final parts = line.split('\t');
      if (parts.length < 4) continue;
      commits.add(
        GitCommit(
          hash: parts[0],
          author: parts[1],
          at: int.tryParse(parts[2]) ?? 0,
          subject: parts.sublist(3).join('\t'),
        ),
      );
    }
  }
  return GitStatusResult(
    isRepo: true,
    branch: branch == 'HEAD' || branch == null || branch.isEmpty
        ? null
        : branch,
    changes: changes,
    commits: commits,
  );
}

String _unquote(String path) {
  if (path.length >= 2 && path.startsWith('"') && path.endsWith('"')) {
    return path.substring(1, path.length - 1);
  }
  return path;
}

Future<GitDiffResult> gitWorkspaceDiff(
  String root, {
  String? path,
  bool staged = false,
}) async {
  final result = await _git(root, [
    'diff',
    '--no-color',
    if (staged) '--cached',
    if (path != null) ...['--', path],
  ]);
  var diff = result.exitCode == 0 ? '${result.stdout}' : '';
  if (diff.trim().isEmpty && path != null && !staged) {
    final status = await _git(root, ['status', '--porcelain', '--', path]);
    if (status.exitCode == 0 &&
        '${status.stdout}'.trimLeft().startsWith('??')) {
      diff = await _syntheticNewFileDiff(root, path);
    }
  }
  return GitDiffResult(diff: diff);
}

Future<String> _syntheticNewFileDiff(String root, String path) async {
  try {
    final file = await readWorkspaceFile(root, path);
    final lines = const LineSplitter().convert(file.text);
    final buffer = StringBuffer()
      ..writeln('diff --git a/$path b/$path')
      ..writeln('new file mode 100644')
      ..writeln('--- /dev/null')
      ..writeln('+++ b/$path')
      ..writeln('@@ -0,0 +1,${lines.length} @@');
    for (final line in lines) {
      buffer.writeln('+$line');
    }
    return buffer.toString();
  } on WorkspaceException {
    return '';
  }
}

Future<PullRequestInfo?> gitWorkspacePullRequest(String root) async {
  final result = await _run('gh', [
    'pr',
    'view',
    '--json',
    'number,title,url,state',
  ], workingDirectory: root);
  if (result.exitCode != 0) return null;
  try {
    final decoded = jsonDecode('${result.stdout}');
    if (decoded is! Map) return null;
    return PullRequestInfo.fromJson(decoded.cast<String, Object?>());
  } on FormatException {
    return null;
  }
}

Future<TerminalRunResult> runWorkspaceCommand(
  String root,
  String command,
) async {
  final trimmed = command.trim();
  if (trimmed.isEmpty) {
    throw const WorkspaceException('命令不能为空');
  }
  final useBash = !Platform.isWindows && File('/bin/bash').existsSync();
  final executable = Platform.isWindows
      ? 'cmd'
      : (useBash ? '/bin/bash' : '/bin/sh');
  final args = Platform.isWindows
      ? ['/c', trimmed]
      : (useBash ? ['--noprofile', '--norc', '-c', trimmed] : ['-c', trimmed]);
  final ProcessResult result;
  try {
    result = await Process.run(
      executable,
      args,
      workingDirectory: root,
      environment: {'BASH_ENV': '', 'ENV': ''},
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(const Duration(seconds: 60));
  } on TimeoutException {
    throw const WorkspaceException('命令执行超时（60 秒）');
  } on ProcessException catch (error) {
    throw WorkspaceException('无法启动 shell：${error.message}');
  }
  final stdoutText = '${result.stdout}';
  final stderrText = '${result.stderr}';
  final output = switch ((stdoutText.isEmpty, stderrText.isEmpty)) {
    (true, _) => stderrText,
    (_, true) => stdoutText,
    _ => '$stdoutText$stderrText',
  };
  return TerminalRunResult(exitCode: result.exitCode, output: output);
}
