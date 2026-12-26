import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

import '../rule_utils.dart';

const _edgeInsetTypes = {'EdgeInsets', 'EdgeInsetsDirectional'};
const _sizedBoxSizeArgs = {'width', 'height', 'dimension'};

/// 禁止 `EdgeInsets.*` 与 `SizedBox` 的宽高使用数字字面量。
class NoRawSpacing extends AnalysisRule {
  NoRawSpacing()
    : super(name: _code.lowerCaseName, description: '间距必须来自设计 token。');

  static const LintCode _code = LintCode(
    'athena_no_raw_spacing',
    '间距必须来自设计 token，不要写数字字面量。',
    correctionMessage: '改用 AthenaSpacing.<token>（xs/sm/md/lg/xl/xxl/xxxl）。',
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
      _NoRawSpacingVisitor(this, context),
    );
  }
}

class _NoRawSpacingVisitor extends SimpleAstVisitor<void> {
  _NoRawSpacingVisitor(this.rule, this.context);

  final NoRawSpacing rule;
  final RuleContext context;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (isTokenDefinitionFile(context)) return;
    final type = instantiatedTypeName(node);
    final isEdgeInsets = _edgeInsetTypes.contains(type);
    final isSizedBox = type == 'SizedBox';
    if (!isEdgeInsets && !isSizedBox) return;

    for (final argument in node.argumentList.arguments) {
      if (!isNumericLiteral(argument)) continue;
      if (isSizedBox && !_sizedBoxSizeArgs.contains(argumentName(argument))) {
        continue;
      }
      rule.reportAtNode(node);
      return;
    }
  }
}
