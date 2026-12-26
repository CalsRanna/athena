import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

import '../rule_utils.dart';

/// 禁止颜色字面量与 `Colors.*` 常量。
class NoRawColor extends AnalysisRule {
  NoRawColor()
    : super(name: _code.lowerCaseName, description: '颜色必须来自设计 token。');

  static const LintCode _code = LintCode(
    'athena_no_raw_color',
    '禁止直接使用 Color 或 Colors，颜色必须来自设计 token。',
    correctionMessage:
        '改用 context.colors.<token>（主题色）或 AthenaColors.<light|dark>.<token>。',
    severity: DiagnosticSeverity.ERROR,
  );

  @override
  LintCode get diagnosticCode => _code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    final visitor = _NoRawColorVisitor(this, context);
    registry.addInstanceCreationExpression(this, visitor);
    registry.addPrefixedIdentifier(this, visitor);
    registry.addPropertyAccess(this, visitor);
  }
}

class _NoRawColorVisitor extends SimpleAstVisitor<void> {
  _NoRawColorVisitor(this.rule, this.context);

  final NoRawColor rule;
  final RuleContext context;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (isTokenDefinitionFile(context)) return;
    if (instantiatedTypeName(node) == 'Color') {
      rule.reportAtNode(node);
    }
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (isTokenDefinitionFile(context)) return;
    if (node.prefix.name == 'Colors') {
      rule.reportAtNode(node);
    }
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (isTokenDefinitionFile(context)) return;
    final target = node.target;
    if (target is PrefixedIdentifier && target.identifier.name == 'Colors') {
      rule.reportAtNode(node);
    }
  }
}
