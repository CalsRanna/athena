import 'package:athena_core/athena_core.dart';

/// 按工具名猜测工具类别（Claude / Pi 等没有统一的 kind 字段时使用）。
ToolKind guessToolKind(String name) {
  final lower = name.toLowerCase();
  if (lower == 'bash' || lower.contains('shell') || lower.contains('exec')) {
    return ToolKind.execute;
  }
  if (lower == 'read' || lower.contains('read')) return ToolKind.read;
  if (lower == 'write' || lower.contains('edit') || lower.contains('patch')) {
    return ToolKind.edit;
  }
  if (lower.contains('delete') || lower.contains('remove')) {
    return ToolKind.delete;
  }
  if (lower.contains('move') || lower.contains('rename')) return ToolKind.move;
  if (lower == 'grep' ||
      lower == 'glob' ||
      lower == 'ls' ||
      lower.contains('search') ||
      lower.contains('find')) {
    return ToolKind.search;
  }
  if (lower.contains('fetch') || lower.contains('web')) return ToolKind.fetch;
  if (lower.contains('think') || lower.contains('plan')) return ToolKind.think;
  return ToolKind.other;
}
