import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/dart/ast/ast.dart';

/// 设计 token 定义文件本身允许出现字面量样式（`packages/ui/lib/src/tokens/`）。
const String _tokenDefinitionSegment = '/lib/src/tokens/';

/// 当前分析文件是否是 token 定义文件。
bool isTokenDefinitionFile(RuleContext context) {
  final path = context.definingUnit.file.path.replaceAll(r'\', '/');
  return path.contains(_tokenDefinitionSegment);
}

/// 实例化表达式的类型名，例如 `EdgeInsets.all(8)` 返回 `EdgeInsets`。
String instantiatedTypeName(InstanceCreationExpression node) =>
    node.constructorName.type.name.lexeme;

/// 参数值是否是数字字面量（含带负号的写法），而不是 token 常量或表达式。
bool isNumericLiteral(Argument argument) {
  final expression = argument.argumentExpression;
  if (expression is IntegerLiteral || expression is DoubleLiteral) return true;
  if (expression is PrefixExpression && expression.operator.lexeme == '-') {
    final operand = expression.operand;
    return operand is IntegerLiteral || operand is DoubleLiteral;
  }
  return false;
}

/// 命名参数的名称，位置参数返回 null。
String? argumentName(Argument argument) {
  if (argument is NamedArgument) return argument.name.lexeme;
  return null;
}
