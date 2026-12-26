import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

import '../rule_utils.dart';

/// 禁止 `Duration(...)`、`Cubic(...)` 构造与 `Curves.*` 常量。
class NoRawMotion extends AnalysisRule {
  NoRawMotion()
    : super(name: _code.lowerCaseName, description: '动效时长与曲线必须来自设计 token。');

  static const LintCode _code = LintCode(
    'athena_no_raw_motion',
    '动效的时长与曲线必须来自设计 token。',
    correctionMessage: '改用 AthenaMotion.<token>（instant/xs/sm/fast/md/base/slow/lg/slower 与 standard/outQuart/outExpo/fold/linear）。',
    severity: DiagnosticSeverity.ERROR,
  );

  @override
  LintCode get diagnosticCode => _code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    final visitor = _NoRawMotionVisitor(this, context);
    registry.addInstanceCreationExpression(this, visitor);
    registry.addPrefixedIdentifier(this, visitor);
  }
}

class _NoRawMotionVisitor extends SimpleAstVisitor<void> {
  _NoRawMotionVisitor(this.rule, this.context);

  final NoRawMotion rule;
  final RuleContext context;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (isTokenDefinitionFile(context)) return;
    final type = instantiatedTypeName(node);
    if (type == 'Duration' || type == 'Cubic') {
      rule.reportAtNode(node);
    }
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (isTokenDefinitionFile(context)) return;
    if (node.prefix.name == 'Curves') {
      rule.reportAtNode(node);
    }
  }
}
