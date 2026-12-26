import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

/// 工作区文件操作错误，由 agent host 转成协议错误。
class WorkspaceException implements Exception {
  const WorkspaceException(this.message);

  final String message;

  @override
  String toString() => message;
}

const _ignoredDirectories = {
  '.git',
  '.dart_tool',
  'build',
  'node_modules',
  '.idea',
  '.vscode',
};
const _maxReadBytes = 512 * 1024;
const _maxSearchFileBytes = 1024 * 1024;
const _maxSearchMatches = 200;

/// 把相对路径解析到工作区根下；拒绝绝对路径与 `..` 越界。
String resolveWorkspacePath(String root, String relative) {
  final normalized = relative.replaceAll('\\', '/');
  if (normalized.startsWith('/')) {
    throw WorkspaceException('路径必须相对于工作区：$relative');
  }
  final segments = <String>[];
  for (final part in normalized.split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part == '..') {
      throw WorkspaceException('路径越出工作区：$relative');
    }
    segments.add(part);
  }
  return [root, ...segments].join(Platform.pathSeparator);
}

String _posixJoin(String parent, String name) =>
    parent.isEmpty ? name : '$parent/$name';

Future<List<WorkspaceFile>> listWorkspaceDirectory(
  String root,
  String relativePath,
) async {
  final directory = Directory(resolveWorkspacePath(root, relativePath));
  if (!await directory.exists()) {
    throw WorkspaceException(
      '目录不存在：${relativePath.isEmpty ? '.' : relativePath}',
    );
  }
  final normalized = relativePath.replaceAll('\\', '/');
  final items = <WorkspaceFile>[];
  await for (final entity in directory.list(followLinks: false)) {
    final name = entity.uri.pathSegments.where((part) => part.isNotEmpty).last;
    if (name.isEmpty) continue;
    final isDirectory = entity is Directory;
    if (isDirectory && _ignoredDirectories.contains(name)) continue;
    items.add(
      WorkspaceFile(
        name: name,
        path: _posixJoin(normalized, name),
        isDirectory: isDirectory,
      ),
    );
  }
  items.sort((a, b) {
    if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return items;
}

Future<FileReadResult> readWorkspaceFile(String root, String path) async {
  final file = File(resolveWorkspacePath(root, path));
  if (!await file.exists()) {
    throw WorkspaceException('文件不存在：$path');
  }
  final length = await file.length();
  final size = length > _maxReadBytes ? _maxReadBytes : length;
  final handle = await file.open();
  List<int> bytes;
  try {
    bytes = await handle.read(size);
  } finally {
    await handle.close();
  }
  if (bytes.take(4096).contains(0)) {
    throw WorkspaceException('不支持预览二进制文件：$path');
  }
  return FileReadResult(
    path: path,
    text: utf8.decode(bytes, allowMalformed: true),
    truncated: length > _maxReadBytes,
  );
}

Future<void> writeWorkspaceFile(String root, String path, String text) async {
  final file = File(resolveWorkspacePath(root, path));
  await file.parent.create(recursive: true);
  await file.writeAsString(text);
}

Future<List<FileSearchMatch>> searchWorkspaceFiles(
  String root, {
  required String query,
  bool caseSensitive = false,
}) async {
  if (query.isEmpty) return const [];
  final needle = caseSensitive ? query : query.toLowerCase();
  final matches = <FileSearchMatch>[];
  final pending = <(Directory, String)>[(Directory(root), '')];
  while (pending.isNotEmpty && matches.length < _maxSearchMatches) {
    final (directory, relativeDir) = pending.removeLast();
    if (!await directory.exists()) continue;
    final entities = await directory.list(followLinks: false).toList();
    entities.sort((a, b) => b.path.compareTo(a.path));
    for (final entity in entities) {
      if (matches.length >= _maxSearchMatches) break;
      final name = entity.uri.pathSegments
          .where((part) => part.isNotEmpty)
          .last;
      final relative = _posixJoin(relativeDir, name);
      if (entity is Directory) {
        if (_ignoredDirectories.contains(name) || name.startsWith('.')) {
          continue;
        }
        pending.add((entity, relative));
        continue;
      }
      if (entity is! File) continue;
      if (await entity.length() > _maxSearchFileBytes) continue;
      final bytes = await entity.readAsBytes();
      if (bytes.take(4096).contains(0)) continue;
      final text = utf8.decode(bytes, allowMalformed: true);
      final lines = const LineSplitter().convert(text);
      for (var index = 0; index < lines.length; index++) {
        final line = lines[index];
        final haystack = caseSensitive ? line : line.toLowerCase();
        if (haystack.contains(needle)) {
          matches.add(
            FileSearchMatch(
              path: relative,
              line: index + 1,
              text: line.length > 240 ? '${line.substring(0, 240)}…' : line,
            ),
          );
          if (matches.length >= _maxSearchMatches) break;
        }
      }
    }
  }
  return matches;
}
