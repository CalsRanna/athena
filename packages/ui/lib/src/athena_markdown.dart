import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:highlight/highlight.dart' as hl;
import 'package:markdown/markdown.dart' as md;

import 'theme/athena_tokens.dart';
import 'tokens/athena_colors.dart';
import 'tokens/athena_radius.dart';
import 'tokens/athena_sizes.dart';
import 'tokens/athena_spacing.dart';
import 'tokens/athena_typography.dart';

/// 用设计 token 渲染 Markdown 文本，代码块按语言做语法高亮。
///
/// 流式回复每次更新 [data] 即可重新渲染；可选中的文本由 [selectable] 控制。
class AthenaMarkdown extends StatelessWidget {
  const AthenaMarkdown({
    super.key,
    required this.data,
    this.baseStyle,
    this.selectable = true,
  });

  final String data;

  /// 正文字体；省略时使用 [AthenaTextStyles.body]。
  final TextStyle? baseStyle;

  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = (baseStyle ?? AthenaTextStyles.body).copyWith(
      color: baseStyle?.color ?? colors.textPrimary,
    );
    return MarkdownBody(
      data: data,
      selectable: selectable,
      styleSheet: _styleSheet(context, base),
      builders: {'pre': _CodeBlockBuilder()},
      softLineBreak: true,
    );
  }
}

MarkdownStyleSheet _styleSheet(BuildContext context, TextStyle base) {
  final colors = context.colors;
  final defaults = MarkdownStyleSheet.fromTheme(Theme.of(context));
  return defaults.copyWith(
    p: base,
    a: base.copyWith(
      color: colors.controlOn,
      decoration: TextDecoration.underline,
      decorationColor: colors.controlOn,
    ),
    em: base.copyWith(fontStyle: FontStyle.italic),
    strong: base.copyWith(fontWeight: AthenaFontWeight.semibold),
    del: base.copyWith(decoration: TextDecoration.lineThrough),
    code: AthenaTextStyles.codeSmall.copyWith(
      color: colors.textPrimary,
      backgroundColor: colors.bgSubtle,
    ),
    blockquote: base.copyWith(color: colors.textSecondary),
    blockquotePadding: const EdgeInsets.symmetric(
      horizontal: AthenaSpacing.md,
      vertical: AthenaSpacing.sm,
    ),
    blockquoteDecoration: BoxDecoration(
      color: colors.bgSubtle,
      borderRadius: BorderRadius.circular(AthenaRadius.sm),
      border: Border(
        left: BorderSide(
          color: colors.borderStrong,
          width: AthenaSize.borderWidthStrong,
        ),
      ),
    ),
    h1: AthenaTextStyles.heading.copyWith(color: colors.textPrimary),
    h2: AthenaTextStyles.title.copyWith(color: colors.textPrimary),
    h3: AthenaTextStyles.bodyStrong.copyWith(color: colors.textPrimary),
    h4: AthenaTextStyles.bodyStrong.copyWith(color: colors.textPrimary),
    h5: AthenaTextStyles.label.copyWith(color: colors.textSecondary),
    h6: AthenaTextStyles.label.copyWith(color: colors.textTertiary),
    h1Padding: const EdgeInsets.only(
      top: AthenaSpacing.md,
      bottom: AthenaSpacing.xs,
    ),
    h2Padding: const EdgeInsets.only(
      top: AthenaSpacing.md,
      bottom: AthenaSpacing.xs,
    ),
    h3Padding: const EdgeInsets.only(
      top: AthenaSpacing.sm,
      bottom: AthenaSpacing.xs,
    ),
    h4Padding: const EdgeInsets.only(
      top: AthenaSpacing.sm,
      bottom: AthenaSpacing.xs,
    ),
    h5Padding: const EdgeInsets.only(top: AthenaSpacing.xs),
    h6Padding: const EdgeInsets.only(top: AthenaSpacing.xs),
    pPadding: EdgeInsets.zero,
    blockSpacing: AthenaSpacing.md,
    listIndent: AthenaSpacing.xl,
    listBullet: base,
    listBulletPadding: const EdgeInsets.only(right: AthenaSpacing.xs),
    tableHead: base.copyWith(
      fontWeight: AthenaFontWeight.semibold,
      color: colors.textPrimary,
    ),
    tableBody: base,
    tableHeadAlign: TextAlign.start,
    tableBorder: TableBorder.all(
      color: colors.borderDefault,
      width: AthenaSize.borderWidth,
    ),
    tableCellsPadding: const EdgeInsets.symmetric(
      horizontal: AthenaSpacing.sm,
      vertical: AthenaSpacing.xs,
    ),
    tableHeadCellsPadding: const EdgeInsets.symmetric(
      horizontal: AthenaSpacing.sm,
      vertical: AthenaSpacing.xs,
    ),
    tableHeadCellsDecoration: BoxDecoration(color: colors.bgSubtle),
    tableColumnWidth: const IntrinsicColumnWidth(),
    codeblockPadding: EdgeInsets.zero,
    codeblockDecoration: const BoxDecoration(),
    codeblockAlign: WrapAlignment.start,
    horizontalRuleDecoration: BoxDecoration(
      border: Border(
        top: BorderSide(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
      ),
    ),
  );
}

/// 把 Markdown 的 `pre` 块渲染成带语法高亮的等宽代码块。
class _CodeBlockBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    String? language;
    for (final child in element.children ?? const <md.Node>[]) {
      if (child is md.Element) {
        final className = child.attributes['class'];
        if (className != null && className.startsWith('language-')) {
          language = className.substring('language-'.length);
        }
      }
    }
    var code = element.textContent;
    if (code.endsWith('\n')) {
      code = code.substring(0, code.length - 1);
    }
    return _AthenaCodeBlock(code: code, language: language);
  }
}

class _AthenaCodeBlock extends StatelessWidget {
  const _AthenaCodeBlock({required this.code, this.language});

  final String code;
  final String? language;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final codeStyle = AthenaTextStyles.code.copyWith(color: colors.textPrimary);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.bgSubtle,
        borderRadius: BorderRadius.circular(AthenaRadius.lg),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(AthenaSpacing.md),
        child: SelectableText.rich(
          TextSpan(
            style: codeStyle,
            children: _highlightSpans(context, code, language),
          ),
        ),
      ),
    );
  }
}

String? _normalizeLanguage(String? language) {
  if (language == null || language.trim().isEmpty) return null;
  final lower = language.trim().toLowerCase();
  const aliases = {
    'ts': 'typescript',
    'js': 'javascript',
    'jsx': 'javascript',
    'tsx': 'typescript',
    'sh': 'bash',
    'shell': 'bash',
    'zsh': 'bash',
    'py': 'python',
    'rb': 'ruby',
    'yml': 'yaml',
    'md': 'markdown',
    'c++': 'cpp',
    'cs': 'csharp',
    'golang': 'go',
    'kt': 'kotlin',
    'rs': 'rust',
  };
  return aliases[lower] ?? lower;
}

List<InlineSpan> _highlightSpans(
  BuildContext context,
  String code,
  String? language,
) {
  final normalized = _normalizeLanguage(language);
  if (normalized == null) return [TextSpan(text: code)];
  final hl.Result result;
  try {
    result = hl.highlight.parse(code, language: normalized);
  } on Object {
    return [TextSpan(text: code)];
  }
  final nodes = result.nodes;
  if (nodes == null) return [TextSpan(text: code)];
  return [for (final node in nodes) _nodeSpan(context, node)];
}

InlineSpan _nodeSpan(BuildContext context, hl.Node node) {
  final children = <InlineSpan>[];
  final value = node.value;
  if (value != null && value.isNotEmpty) children.add(TextSpan(text: value));
  final childNodes = node.children;
  if (childNodes != null) {
    for (final child in childNodes) {
      children.add(_nodeSpan(context, child));
    }
  }
  final className = node.className;
  return TextSpan(
    style: className == null
        ? null
        : AthenaTextStyles.code.copyWith(
            color: _syntaxColor(context.colors, className),
          ),
    children: children,
  );
}

Color _syntaxColor(AthenaColors colors, String className) {
  for (final name in className.split(RegExp(r'\s+'))) {
    switch (name) {
      case 'keyword':
      case 'literal':
      case 'selector-tag':
      case 'tag':
      case 'name':
        return colors.syntaxKeyword;
      case 'string':
      case 'regexp':
      case 'addition':
      case 'attribute':
      case 'symbol':
      case 'template-tag':
      case 'selector-attr':
        return colors.syntaxString;
      case 'number':
      case 'bullet':
      case 'template-variable':
      case 'variable.language_':
        return colors.syntaxNumber;
      case 'title':
      case 'title.function_':
      case 'function':
      case 'section':
      case 'selector-id':
      case 'selector-class':
      case 'attr':
      case 'property':
        return colors.syntaxFunction;
      case 'type':
      case 'built_in':
      case 'title.class_':
      case 'title.class':
      case 'class':
        return colors.syntaxType;
      case 'comment':
      case 'quote':
      case 'doctag':
      case 'meta':
      case 'subst':
        return colors.syntaxComment;
    }
  }
  // 带后缀的类名（如 title.function_ 的其他版本）做一次包含匹配。
  if (className.contains('keyword')) return colors.syntaxKeyword;
  if (className.contains('comment')) return colors.syntaxComment;
  if (className.contains('string')) return colors.syntaxString;
  if (className.contains('number')) return colors.syntaxNumber;
  if (className.contains('type') ||
      className.contains('class') ||
      className.contains('built_in')) {
    return colors.syntaxType;
  }
  if (className.contains('title') || className.contains('function')) {
    return colors.syntaxFunction;
  }
  return colors.textPrimary;
}
