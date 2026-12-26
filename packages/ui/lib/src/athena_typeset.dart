/// 中英混排排版工具。
///
/// 中文与拉丁字母、数字直接相邻时，按《中文排版需求》加入窄空格（U+2009，
/// 约 1/8 em，小于四分之一个汉字宽），让混排文字更透气。
library;

const String _thinSpace = '\u2009';

bool _isCjkIdeograph(int rune) =>
    (rune >= 0x3400 && rune <= 0x4DBF) ||
    (rune >= 0x4E00 && rune <= 0x9FFF) ||
    (rune >= 0xF900 && rune <= 0xFAFF);

bool _isLatinOrDigit(int rune) =>
    (rune >= 0x30 && rune <= 0x39) ||
    (rune >= 0x41 && rune <= 0x5A) ||
    (rune >= 0x61 && rune <= 0x7A) ||
    rune == 0x25; // %

/// 在汉字与拉丁字母/数字的交界处插入窄空格。
String athenaTypesetMixedScript(String text, {String separator = _thinSpace}) {
  if (text.isEmpty) return text;
  final runes = text.runes.toList(growable: false);
  final buffer = StringBuffer();
  for (var i = 0; i < runes.length; i++) {
    final rune = runes[i];
    buffer.writeCharCode(rune);
    if (i + 1 >= runes.length) continue;
    final next = runes[i + 1];
    final needsSpace =
        (_isCjkIdeograph(rune) && _isLatinOrDigit(next)) ||
        (_isLatinOrDigit(rune) && _isCjkIdeograph(next));
    if (needsSpace) buffer.write(separator);
  }
  return buffer.toString();
}

/// 对 Markdown 文本做中英混排处理：跳过围栏代码块与行内代码，避免改动代码。
String athenaTypesetMarkdown(String markdown) {
  if (markdown.isEmpty) return markdown;
  final lines = markdown.split('\n');
  var inFence = false;
  final out = <String>[];
  for (final line in lines) {
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
      inFence = !inFence;
      out.add(line);
      continue;
    }
    if (inFence) {
      out.add(line);
      continue;
    }
    if (!line.contains('`')) {
      out.add(athenaTypesetMixedScript(line));
      continue;
    }
    final parts = line.split('`');
    for (var i = 0; i < parts.length; i += 2) {
      parts[i] = athenaTypesetMixedScript(parts[i]);
    }
    out.add(parts.join('`'));
  }
  return out.join('\n');
}
