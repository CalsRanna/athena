/// 工作台面板所需的文件、Git、终端与旁路问答契约。
library;

import 'json.dart';

/// `files.list` 参数：列出一个目录（相对会话工作区根）。
class FilesListParams {
  const FilesListParams({required this.sessionId, this.path = ''});

  factory FilesListParams.fromJson(JsonMap json) => FilesListParams(
    sessionId: jsonString(json, 'sessionId'),
    path: jsonStringOrNull(json, 'path') ?? '',
  );

  final String sessionId;

  /// 相对工作区根的路径；空字符串表示根目录。
  final String path;

  JsonMap toJson() => {
    'sessionId': sessionId,
    if (path.isNotEmpty) 'path': path,
  };
}

/// 文件树中的一项。
class WorkspaceFile {
  const WorkspaceFile({
    required this.name,
    required this.path,
    required this.isDirectory,
  });

  factory WorkspaceFile.fromJson(JsonMap json) => WorkspaceFile(
    name: jsonString(json, 'name'),
    path: jsonString(json, 'path'),
    isDirectory: jsonBool(json, 'isDirectory'),
  );

  final String name;

  /// 相对工作区根、以 `/` 分隔的路径。
  final String path;
  final bool isDirectory;

  JsonMap toJson() => {'name': name, 'path': path, 'isDirectory': isDirectory};
}

/// `files.read` 参数。
class FilesReadParams {
  const FilesReadParams({required this.sessionId, required this.path});

  factory FilesReadParams.fromJson(JsonMap json) => FilesReadParams(
    sessionId: jsonString(json, 'sessionId'),
    path: jsonString(json, 'path'),
  );

  final String sessionId;
  final String path;

  JsonMap toJson() => {'sessionId': sessionId, 'path': path};
}

/// `files.read` 结果。
class FileReadResult {
  const FileReadResult({
    required this.path,
    required this.text,
    this.truncated = false,
  });

  factory FileReadResult.fromJson(JsonMap json) => FileReadResult(
    path: jsonString(json, 'path'),
    text: jsonString(json, 'text'),
    truncated: json['truncated'] == true,
  );

  final String path;
  final String text;

  /// 文件超过上限时截断。
  final bool truncated;

  JsonMap toJson() => {
    'path': path,
    'text': text,
    if (truncated) 'truncated': true,
  };
}

/// `files.write` 参数。
class FilesWriteParams {
  const FilesWriteParams({
    required this.sessionId,
    required this.path,
    required this.text,
  });

  factory FilesWriteParams.fromJson(JsonMap json) => FilesWriteParams(
    sessionId: jsonString(json, 'sessionId'),
    path: jsonString(json, 'path'),
    text: jsonString(json, 'text'),
  );

  final String sessionId;
  final String path;
  final String text;

  JsonMap toJson() => {'sessionId': sessionId, 'path': path, 'text': text};
}

/// `files.search` 参数：在工作区文本文件中按行搜索。
class FilesSearchParams {
  const FilesSearchParams({
    required this.sessionId,
    required this.query,
    this.caseSensitive = false,
  });

  factory FilesSearchParams.fromJson(JsonMap json) => FilesSearchParams(
    sessionId: jsonString(json, 'sessionId'),
    query: jsonString(json, 'query'),
    caseSensitive: json['caseSensitive'] == true,
  );

  final String sessionId;
  final String query;
  final bool caseSensitive;

  JsonMap toJson() => {
    'sessionId': sessionId,
    'query': query,
    if (caseSensitive) 'caseSensitive': true,
  };
}

/// 一条搜索命中。
class FileSearchMatch {
  const FileSearchMatch({
    required this.path,
    required this.line,
    required this.text,
  });

  factory FileSearchMatch.fromJson(JsonMap json) => FileSearchMatch(
    path: jsonString(json, 'path'),
    line: jsonInt(json, 'line'),
    text: jsonString(json, 'text'),
  );

  final String path;

  /// 1 起始的行号。
  final int line;
  final String text;

  JsonMap toJson() => {'path': path, 'line': line, 'text': text};
}

/// `git.status` 参数。
class GitStatusParams {
  const GitStatusParams({required this.sessionId});

  factory GitStatusParams.fromJson(JsonMap json) =>
      GitStatusParams(sessionId: jsonString(json, 'sessionId'));

  final String sessionId;

  JsonMap toJson() => {'sessionId': sessionId};
}

/// Git 工作区的一处改动。
class GitChange {
  const GitChange({required this.path, required this.status});

  factory GitChange.fromJson(JsonMap json) => GitChange(
    path: jsonString(json, 'path'),
    status: jsonString(json, 'status'),
  );

  final String path;

  /// `git status --porcelain` 的两位状态码（如 ` M`、`??`、`M `）。
  final String status;

  JsonMap toJson() => {'path': path, 'status': status};
}

/// 一条 Git 提交记录。
class GitCommit {
  const GitCommit({
    required this.hash,
    required this.author,
    required this.subject,
    required this.at,
  });

  factory GitCommit.fromJson(JsonMap json) => GitCommit(
    hash: jsonString(json, 'hash'),
    author: jsonString(json, 'author'),
    subject: jsonString(json, 'subject'),
    at: jsonInt(json, 'at'),
  );

  final String hash;
  final String author;
  final String subject;

  /// Unix 秒。
  final int at;

  JsonMap toJson() => {
    'hash': hash,
    'author': author,
    'subject': subject,
    'at': at,
  };
}

/// `git.status` 结果。
class GitStatusResult {
  const GitStatusResult({
    required this.isRepo,
    this.branch,
    this.changes = const [],
    this.commits = const [],
  });

  factory GitStatusResult.fromJson(JsonMap json) => GitStatusResult(
    isRepo: jsonBool(json, 'isRepo'),
    branch: jsonStringOrNull(json, 'branch'),
    changes: [
      for (final item in jsonListOrNull(json, 'changes') ?? const [])
        GitChange.fromJson(jsonValueMap(item, r'$.changes[]')),
    ],
    commits: [
      for (final item in jsonListOrNull(json, 'commits') ?? const [])
        GitCommit.fromJson(jsonValueMap(item, r'$.commits[]')),
    ],
  );

  final bool isRepo;
  final String? branch;
  final List<GitChange> changes;
  final List<GitCommit> commits;

  JsonMap toJson() => {
    'isRepo': isRepo,
    ...withOptional({}, 'branch', branch),
    if (changes.isNotEmpty)
      'changes': changes.map((change) => change.toJson()).toList(),
    if (commits.isNotEmpty)
      'commits': commits.map((commit) => commit.toJson()).toList(),
  };
}

/// `git.diff` 参数。
class GitDiffParams {
  const GitDiffParams({
    required this.sessionId,
    this.path,
    this.staged = false,
  });

  factory GitDiffParams.fromJson(JsonMap json) => GitDiffParams(
    sessionId: jsonString(json, 'sessionId'),
    path: jsonStringOrNull(json, 'path'),
    staged: json['staged'] == true,
  );

  final String sessionId;
  final String? path;
  final bool staged;

  JsonMap toJson() => {
    'sessionId': sessionId,
    ...withOptional({}, 'path', path),
    if (staged) 'staged': true,
  };
}

/// `git.diff` 结果（unified diff 文本）。
class GitDiffResult {
  const GitDiffResult({required this.diff});

  factory GitDiffResult.fromJson(JsonMap json) =>
      GitDiffResult(diff: jsonString(json, 'diff'));

  final String diff;

  JsonMap toJson() => {'diff': diff};
}

/// `git.pr` 参数。
class GitPullRequestParams {
  const GitPullRequestParams({required this.sessionId});

  factory GitPullRequestParams.fromJson(JsonMap json) =>
      GitPullRequestParams(sessionId: jsonString(json, 'sessionId'));

  final String sessionId;

  JsonMap toJson() => {'sessionId': sessionId};
}

/// 当前分支关联的 Pull Request（通过 `gh` 查询）。
class PullRequestInfo {
  const PullRequestInfo({
    required this.number,
    required this.title,
    required this.url,
    required this.state,
  });

  factory PullRequestInfo.fromJson(JsonMap json) => PullRequestInfo(
    number: jsonInt(json, 'number'),
    title: jsonString(json, 'title'),
    url: jsonString(json, 'url'),
    state: jsonString(json, 'state'),
  );

  final int number;
  final String title;
  final String url;
  final String state;

  JsonMap toJson() => {
    'number': number,
    'title': title,
    'url': url,
    'state': state,
  };
}

/// `terminal.run` 参数：在会话工作目录里执行一条 shell 命令。
class TerminalRunParams {
  const TerminalRunParams({required this.sessionId, required this.command});

  factory TerminalRunParams.fromJson(JsonMap json) => TerminalRunParams(
    sessionId: jsonString(json, 'sessionId'),
    command: jsonString(json, 'command'),
  );

  final String sessionId;
  final String command;

  JsonMap toJson() => {'sessionId': sessionId, 'command': command};
}

/// `terminal.run` 结果。
class TerminalRunResult {
  const TerminalRunResult({required this.exitCode, required this.output});

  factory TerminalRunResult.fromJson(JsonMap json) => TerminalRunResult(
    exitCode: jsonInt(json, 'exitCode'),
    output: jsonString(json, 'output'),
  );

  final int exitCode;
  final String output;

  JsonMap toJson() => {'exitCode': exitCode, 'output': output};
}

/// `sessions.sideQuestion` 参数：不影响主线程的旁路问答。
class SideQuestionParams {
  const SideQuestionParams({required this.sessionId, required this.question});

  factory SideQuestionParams.fromJson(JsonMap json) => SideQuestionParams(
    sessionId: jsonString(json, 'sessionId'),
    question: jsonString(json, 'question'),
  );

  final String sessionId;
  final String question;

  JsonMap toJson() => {'sessionId': sessionId, 'question': question};
}

/// `sessions.sideQuestion` 结果。
class SideQuestionResult {
  const SideQuestionResult({required this.answer});

  factory SideQuestionResult.fromJson(JsonMap json) =>
      SideQuestionResult(answer: jsonString(json, 'answer'));

  final String answer;

  JsonMap toJson() => {'answer': answer};
}
