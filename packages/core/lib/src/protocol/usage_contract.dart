/// 用量与费用统计契约。
library;

import 'json.dart';

/// 单个模型的用量汇总。
class UsageModelSummary {
  const UsageModelSummary({
    required this.model,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheWriteTokens,
    required this.costUsd,
  });

  factory UsageModelSummary.fromJson(JsonMap json) => UsageModelSummary(
    model: jsonString(json, 'model'),
    inputTokens: jsonInt(json, 'inputTokens'),
    outputTokens: jsonInt(json, 'outputTokens'),
    cacheReadTokens: jsonInt(json, 'cacheReadTokens'),
    cacheWriteTokens: jsonInt(json, 'cacheWriteTokens'),
    costUsd: jsonDoubleOrNull(json, 'costUsd'),
  );

  final String model;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheWriteTokens;
  final double? costUsd;

  JsonMap toJson() => {
    'model': model,
    'inputTokens': inputTokens,
    'outputTokens': outputTokens,
    'cacheReadTokens': cacheReadTokens,
    'cacheWriteTokens': cacheWriteTokens,
    'costUsd': costUsd,
  };
}

/// 全部会话的用量与费用汇总。
class UsageSummary {
  const UsageSummary({
    required this.sessionCount,
    required this.turnCount,
    required this.toolCount,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheWriteTokens,
    required this.costUsd,
    required this.models,
  });

  factory UsageSummary.fromJson(JsonMap json) => UsageSummary(
    sessionCount: jsonInt(json, 'sessionCount'),
    turnCount: jsonInt(json, 'turnCount'),
    toolCount: jsonInt(json, 'toolCount'),
    inputTokens: jsonInt(json, 'inputTokens'),
    outputTokens: jsonInt(json, 'outputTokens'),
    cacheReadTokens: jsonInt(json, 'cacheReadTokens'),
    cacheWriteTokens: jsonInt(json, 'cacheWriteTokens'),
    costUsd: jsonDoubleOrNull(json, 'costUsd'),
    models: [
      for (final item in jsonListOrNull(json, 'models') ?? const [])
        UsageModelSummary.fromJson(jsonValueMap(item, r'$.models[]')),
    ],
  );

  final int sessionCount;
  final int turnCount;
  final int toolCount;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheWriteTokens;

  /// 所有已定价模型的费用合计；agent 未返回费用时为 null。
  final double? costUsd;
  final List<UsageModelSummary> models;

  JsonMap toJson() => {
    'sessionCount': sessionCount,
    'turnCount': turnCount,
    'toolCount': toolCount,
    'inputTokens': inputTokens,
    'outputTokens': outputTokens,
    'cacheReadTokens': cacheReadTokens,
    'cacheWriteTokens': cacheWriteTokens,
    'costUsd': costUsd,
    if (models.isNotEmpty)
      'models': models.map((model) => model.toJson()).toList(),
  };
}
