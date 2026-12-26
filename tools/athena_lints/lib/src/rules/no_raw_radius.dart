import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

import '../rule_utils.dart';

const _radiusTypes = {'Radius', 'BorderRadius'};

/// 禁止 `Radius.circular` / `BorderRadius.circular` 使用数字字面量。
class NoRawRadius extends AnalysisRule {
  NoRawRadius()
    : super(name: _code.lowerCaseName, description: '圆角必须来自设计 token。');

  static const LintCode _code = LintCode(
    'athena_no_raw_radius',
    '圆角必须来自设计 token，不要写数字字面量。',
    correctionMessage:
        '改用 AthenaRadius.<token>（xs/sm/md/lg/xl/xxl/dialog/pill）。',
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
      _NoRawRadiusVisitor(this, context),
    );
  }
}

class _NoRawRadiusVisitor extends SimpleAstVisitor<void> {
  _NoRawRadiusVisitor(this.rule, this.context);

  final NoRawRadius rule;
  final RuleContext context;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (isTokenDefinitionFile(context)) return;
    if (!_radiusTypes.contains(instantiatedTypeName(node))) return;
    if (node.argumentList.arguments.any(isNumericLiteral)) {
      rule.reportAtNode(node);
    }
  }
}
