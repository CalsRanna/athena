import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

import '../rule_utils.dart';

/// 禁止 `TextStyle(...)` 构造。
class NoRawTextStyle extends AnalysisRule {
  NoRawTextStyle()
    : super(name: _code.lowerCaseName, description: '文字样式必须来自设计 token。');

  static const LintCode _code = LintCode(
    'athena_no_raw_text_style',
    '禁止直接构造 TextStyle，文字样式必须来自设计 token。',
    correctionMessage: '改用 AthenaTextStyles.<token>（caption/label/body/bodyStrong/title/heading/code/codeSmall），再用 copyWith 取色。',
    severity: DiagnosticSeverity.ERROR,
  );

  @override
  LintCode get diagnosticCode => _code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    registry.addInstanceCreationExpression(
      this,
      _NoRawTextStyleVisitor(this, context),
    );
  }
}

class _NoRawTextStyleVisitor extends SimpleAstVisitor<void> {
  _NoRawTextStyleVisitor(this.rule, this.context);

  final NoRawTextStyle rule;
  final RuleContext context;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (isTokenDefinitionFile(context)) return;
    if (instantiatedTypeName(node) == 'TextStyle') {
      rule.reportAtNode(node);
    }
  }
}
