/// 工具调用相关的线程类型（移植自 Kettu `src/shared/thread.ts` 的 ToolEntry 部分）。
library;

import '../protocol/json.dart';
import 'user_content.dart';

/// 工具调用类别。
enum ToolKind {
  read('read'),
  edit('edit'),
  delete('delete'),
  move('move'),
  search('search'),
  execute('execute'),
  think('think'),
  fetch('fetch'),
  switchMode('switch_mode'),
  other('other');

  const ToolKind(this.wireName);

  final String wireName;

  static ToolKind fromWire(String value) => values.firstWhere(
    (kind) => kind.wireName == value,
    orElse: () => throw FormatException('Unknown ToolKind: $value'),
  );
}

/// 工具调用状态。ACP 没有 cancelled：回合在工具结束前结束时由主机置为 cancelled。
enum ToolStatus {
  pending('pending'),
  inProgress('in_progress'),
  completed('completed'),
  failed('failed'),
  cancelled('cancelled');

  const ToolStatus(this.wireName);

  final String wireName;

  static ToolStatus fromWire(String value) => values.firstWhere(
    (status) => status.wireName == value,
    orElse: () => throw FormatException('Unknown ToolStatus: $value'),
  );
}

/// 权限选项/用户回答的种类。
enum PermissionKind {
  allowOnce('allow_once'),
  allowAlways('allow_always'),
  rejectOnce('reject_once'),
  rejectAlways('reject_always');

  const PermissionKind(this.wireName);

  final String wireName;

  static PermissionKind fromWire(String value) => values.firstWhere(
    (kind) => kind.wireName == value,
    orElse: () => throw FormatException('Unknown PermissionKind: $value'),
  );
}

/// 工具调用输出的一条内容。
sealed class ToolContent {
  const ToolContent();

  factory ToolContent.fromJson(JsonMap json) {
    switch (json['type']) {
      case 'markdown':
        return MarkdownToolContent(
          markdown: jsonString(json, 'markdown'),
          trailingNewline: json['trailingNewline'] == true ? true : null,
        );
      case 'diff':
        return DiffToolContent(
          path: jsonString(json, 'path'),
          oldText: jsonStringOrNull(json, 'oldText'),
          newText: jsonString(json, 'newText'),
          oldStart: jsonIntOrNull(json, 'oldStart'),
          newStart: jsonIntOrNull(json, 'newStart'),
          atStart: json['atStart'] == true ? true : null,
          atEnd: json['atEnd'] == true ? true : null,
          hunks: jsonListOrNull(json, 'hunks')
              ?.map(
                (item) => DiffHunk.fromJson(jsonValueMap(item, r'$.hunks[]')),
              )
              .toList(growable: false),
          oldLineCount: jsonIntOrNull(json, 'oldLineCount'),
          newLineCount: jsonIntOrNull(json, 'newLineCount'),
          beforeUnknown: json['beforeUnknown'] == true ? true : null,
          oldEol: jsonStringOrNull(json, 'oldEol'),
        );
      case 'ref':
        return RefToolContent(ref: ContentRef.fromJson(jsonMap(json, 'ref')));
      default:
        throw FormatException('Unknown ToolContent type: ${json['type']}');
    }
  }

  JsonMap toJson();
}

final class MarkdownToolContent extends ToolContent {
  const MarkdownToolContent({required this.markdown, this.trailingNewline});

  final String markdown;

  /// 流式命令输出拼接时原文本末尾是否带换行。
  final bool? trailingNewline;

  @override
  JsonMap toJson() => {
    'type': 'markdown',
    'markdown': markdown,
    if (trailingNewline == true) 'trailingNewline': true,
  };
}

/// 结构化 Diff 中的单个变更块，行号从 1 开始。
class DiffHunk {
  const DiffHunk({
    required this.oldStart,
    required this.newStart,
    required this.oldText,
    required this.newText,
    this.atStart,
    this.atEnd,
  });

  factory DiffHunk.fromJson(JsonMap json) => DiffHunk(
    oldStart: jsonInt(json, 'oldStart'),
    newStart: jsonInt(json, 'newStart'),
    oldText: jsonString(json, 'oldText'),
    newText: jsonString(json, 'newText'),
    atStart: json['atStart'] == true ? true : null,
    atEnd: json['atEnd'] == true ? true : null,
  );

  final int oldStart;
  final int newStart;
  final String oldText;
  final String newText;
  final bool? atStart;
  final bool? atEnd;

  JsonMap toJson() => {
    'oldStart': oldStart,
    'newStart': newStart,
    'oldText': oldText,
    'newText': newText,
    if (atStart == true) 'atStart': true,
    if (atEnd == true) 'atEnd': true,
  };
}

final class DiffToolContent extends ToolContent {
  const DiffToolContent({
    required this.path,
    required this.oldText,
    required this.newText,
    this.oldStart,
    this.newStart,
    this.atStart,
    this.atEnd,
    this.hunks,
    this.oldLineCount,
    this.newLineCount,
    this.beforeUnknown,
    this.oldEol,
  });

  final String path;
  final String? oldText;
  final String newText;
  final int? oldStart;
  final int? newStart;
  final bool? atStart;
  final bool? atEnd;

  /// 多 Hunk 列表（`length >= 2`）；存在时外层 `oldText`/`newText` 固定为空串。
  final List<DiffHunk>? hunks;
  final int? oldLineCount;
  final int? newLineCount;

  /// `oldText` 为 null 是因为此前内容未知（撤销时永不删除）。
  final bool? beforeUnknown;
  final String? oldEol;

  @override
  JsonMap toJson() => {
    'type': 'diff',
    'path': path,
    'oldText': oldText,
    'newText': newText,
    ...withOptional({}, 'oldStart', oldStart),
    ...withOptional({}, 'newStart', newStart),
    if (atStart == true) 'atStart': true,
    if (atEnd == true) 'atEnd': true,
    ...withOptional(
      {},
      'hunks',
      hunks?.map((hunk) => hunk.toJson()).toList(growable: false),
    ),
    ...withOptional({}, 'oldLineCount', oldLineCount),
    ...withOptional({}, 'newLineCount', newLineCount),
    if (beforeUnknown == true) 'beforeUnknown': true,
    ...withOptional({}, 'oldEol', oldEol),
  };
}

final class RefToolContent extends ToolContent {
  const RefToolContent({required this.ref});

  final ContentRef ref;

  @override
  JsonMap toJson() => {'type': 'ref', 'ref': ref.toJson()};
}

/// 权限卡片上的一个选项。
class PermissionOption {
  const PermissionOption({
    required this.id,
    required this.name,
    required this.kind,
    this.description,
    this.preferred,
    this.note,
  });

  factory PermissionOption.fromJson(JsonMap json) => PermissionOption(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    kind: PermissionKind.fromWire(jsonString(json, 'kind')),
    description: jsonStringOrNull(json, 'description'),
    preferred: json['preferred'] == true ? true : null,
    note: json['note'] == true ? true : null,
  );

  final String id;
  final String name;
  final PermissionKind kind;
  final String? description;
  final bool? preferred;
  final bool? note;

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'kind': kind.wireName,
    ...withOptional({}, 'description', description),
    if (preferred == true) 'preferred': true,
    if (note == true) 'note': true,
  };
}

/// 多步提问中的一个问题选项。
class QuestionOption {
  const QuestionOption({required this.label, this.description});

  factory QuestionOption.fromJson(JsonMap json) => QuestionOption(
    label: jsonString(json, 'label'),
    description: jsonStringOrNull(json, 'description'),
  );

  final String label;
  final String? description;

  JsonMap toJson() => {
    'label': label,
    ...withOptional({}, 'description', description),
  };
}

/// 结构化提问中的一个问题。
class PendingQuestion {
  const PendingQuestion({
    required this.header,
    required this.question,
    required this.multiSelect,
    required this.options,
    required this.allowsText,
    required this.secret,
  });

  factory PendingQuestion.fromJson(JsonMap json) => PendingQuestion(
    header: jsonString(json, 'header'),
    question: jsonString(json, 'question'),
    multiSelect: jsonBool(json, 'multiSelect'),
    options: jsonList(json, 'options')
        .map(
          (item) => QuestionOption.fromJson(jsonValueMap(item, r'$.options[]')),
        )
        .toList(growable: false),
    allowsText: jsonBool(json, 'allowsText'),
    secret: jsonBool(json, 'secret'),
  );

  final String header;
  final String question;
  final bool multiSelect;
  final List<QuestionOption> options;
  final bool allowsText;
  final bool secret;

  JsonMap toJson() => {
    'header': header,
    'question': question,
    'multiSelect': multiSelect,
    'options': options.map((option) => option.toJson()).toList(),
    'allowsText': allowsText,
    'secret': secret,
  };
}

/// 用户对一个问题给出的回答。
class QuestionAnswer {
  const QuestionAnswer({
    required this.question,
    required this.choices,
    this.text,
  });

  factory QuestionAnswer.fromJson(JsonMap json) => QuestionAnswer(
    question: jsonInt(json, 'question'),
    choices: jsonIntList(json, 'choices'),
    text: jsonStringOrNull(json, 'text'),
  );

  /// 问题在提问列表中的位置。
  final int question;
  final List<int> choices;
  final String? text;

  JsonMap toJson() => {
    'question': question,
    'choices': choices,
    ...withOptional({}, 'text', text),
  };
}

/// 提问回答后卡片保留的一条结果（秘密问题不留答案）。
class AnsweredQuestion {
  const AnsweredQuestion({
    required this.question,
    required this.answered,
    this.answer,
  });

  factory AnsweredQuestion.fromJson(JsonMap json) => AnsweredQuestion(
    question: jsonString(json, 'question'),
    answered: jsonBool(json, 'answered'),
    answer: jsonStringOrNull(json, 'answer'),
  );

  final String question;
  final bool answered;
  final String? answer;

  JsonMap toJson() => {
    'question': question,
    'answered': answered,
    ...withOptional({}, 'answer', answer),
  };
}

/// 表单回答中保留的一项。
class AnsweredField {
  const AnsweredField({required this.title, required this.value});

  factory AnsweredField.fromJson(JsonMap json) => AnsweredField(
    title: jsonString(json, 'title'),
    value: jsonString(json, 'value'),
  );

  final String title;
  final String value;

  JsonMap toJson() => {'title': title, 'value': value};
}

/// 待批准的权限请求。
class PendingPermission {
  const PendingPermission({
    required this.requestId,
    required this.options,
    this.questions,
    this.questionsTogether,
    this.mustAsk,
    this.plan,
    this.risky,
    this.risk,
    this.reason,
  });

  factory PendingPermission.fromJson(JsonMap json) {
    final plan = json['plan'];
    return PendingPermission(
      requestId: jsonString(json, 'requestId'),
      options: jsonList(json, 'options')
          .map(
            (item) =>
                PermissionOption.fromJson(jsonValueMap(item, r'$.options[]')),
          )
          .toList(growable: false),
      questions: jsonListOrNull(json, 'questions')
          ?.map(
            (item) =>
                PendingQuestion.fromJson(jsonValueMap(item, r'$.questions[]')),
          )
          .toList(growable: false),
      questionsTogether: json['questionsTogether'] == true ? true : null,
      mustAsk: json['mustAsk'] == true ? true : null,
      plan: plan == null
          ? null
          : PendingPlan.fromJson(jsonValueMap(plan, r'$.plan')),
      risky: json['risky'] == true ? true : null,
      risk: jsonStringOrNull(json, 'risk') == null
          ? null
          : PermissionRisk.fromWire(jsonString(json, 'risk')),
      reason: jsonStringOrNull(json, 'reason'),
    );
  }

  final String requestId;
  final List<PermissionOption> options;

  /// 提问的问题列表；回答时一起提交。
  final List<PendingQuestion>? questions;
  final bool? questionsTogether;

  /// 用户自己的规则要求必须询问，已保存的允许不能直接回答。
  final bool? mustAsk;

  /// 等待批准的 Agent 计划。
  final PendingPlan? plan;

  /// 旧版布尔风险标记；存在 [risk] 时以 [risk] 为准。
  final bool? risky;
  final PermissionRisk? risk;

  /// 主进程给出的拦截原因说明。
  final String? reason;

  JsonMap toJson() => {
    'requestId': requestId,
    'options': options.map((option) => option.toJson()).toList(),
    ...withOptional(
      {},
      'questions',
      questions?.map((question) => question.toJson()).toList(),
    ),
    if (questionsTogether == true) 'questionsTogether': true,
    if (mustAsk == true) 'mustAsk': true,
    if (plan != null) 'plan': plan!.toJson(),
    if (risky == true) 'risky': true,
    ...withOptional({}, 'risk', risk?.wireName),
    ...withOptional({}, 'reason', reason),
  };
}

/// 待批准的计划。
class PendingPlan {
  const PendingPlan({required this.markdown, required this.previous});

  factory PendingPlan.fromJson(JsonMap json) => PendingPlan(
    markdown: jsonString(json, 'markdown'),
    previous: jsonStringOrNull(json, 'previous'),
  );

  final String markdown;
  final String? previous;

  JsonMap toJson() => {'markdown': markdown, 'previous': previous};
}

/// 权限风险等级。
enum PermissionRisk {
  safe('safe'),
  risky('risky'),
  destructive('destructive');

  const PermissionRisk(this.wireName);

  final String wireName;

  static PermissionRisk fromWire(String value) => values.firstWhere(
    (risk) => risk.wireName == value,
    orElse: () => throw FormatException('Unknown PermissionRisk: $value'),
  );
}

/// 权限结果由哪一层级直接回答。
enum PermissionResultBy {
  routine('routine'),
  task('task'),
  bot('bot'),
  side('side');

  const PermissionResultBy(this.wireName);

  final String wireName;

  static PermissionResultBy fromWire(String value) => values.firstWhere(
    (by) => by.wireName == value,
    orElse: () => throw FormatException('Unknown PermissionResultBy: $value'),
  );
}

/// 权限请求的处理结果；没有回答时为 null（不是此联合中的分支）。
sealed class PermissionResult {
  const PermissionResult();

  static PermissionResult? fromJson(Object? value) {
    if (value == null) return null;
    if (value == 'cancelled') return const PermissionCancelled();
    if (value == 'withdrawn') return const PermissionWithdrawn();
    final json = jsonValueMap(value, r'$.permissionResult');
    return PermissionOptionResult(
      optionId: jsonString(json, 'optionId'),
      kind: PermissionKind.fromWire(jsonString(json, 'kind')),
      by: jsonStringOrNull(json, 'by') == null
          ? null
          : PermissionResultBy.fromWire(jsonString(json, 'by')),
      name: jsonStringOrNull(json, 'name'),
      questions: jsonListOrNull(json, 'questions')
          ?.map(
            (item) => AnsweredQuestion.fromJson(
              jsonValueMap(item, r'$.permissionResult.questions[]'),
            ),
          )
          .toList(growable: false),
      note: jsonStringOrNull(json, 'note'),
      fields: jsonListOrNull(json, 'fields')
          ?.map(
            (item) => AnsweredField.fromJson(
              jsonValueMap(item, r'$.permissionResult.fields[]'),
            ),
          )
          .toList(growable: false),
    );
  }

  Object toJson();
}

final class PermissionOptionResult extends PermissionResult {
  const PermissionOptionResult({
    required this.optionId,
    required this.kind,
    this.by,
    this.name,
    this.questions,
    this.note,
    this.fields,
  });

  final String optionId;
  final PermissionKind kind;
  final PermissionResultBy? by;

  /// 提问的名称。
  final String? name;
  final List<AnsweredQuestion>? questions;

  /// 随回答附带的说明（如对计划的修改意见）。
  final String? note;
  final List<AnsweredField>? fields;

  @override
  JsonMap toJson() => {
    'optionId': optionId,
    'kind': kind.wireName,
    ...withOptional({}, 'by', by?.wireName),
    ...withOptional({}, 'name', name),
    ...withOptional(
      {},
      'questions',
      questions?.map((question) => question.toJson()).toList(),
    ),
    ...withOptional({}, 'note', note),
    ...withOptional(
      {},
      'fields',
      fields?.map((field) => field.toJson()).toList(),
    ),
  };
}

final class PermissionCancelled extends PermissionResult {
  const PermissionCancelled();

  @override
  String toJson() => 'cancelled';
}

final class PermissionWithdrawn extends PermissionResult {
  const PermissionWithdrawn();

  @override
  String toJson() => 'withdrawn';
}

/// 工具调用指向的位置。
class ToolLocation {
  const ToolLocation({required this.path, this.line});

  factory ToolLocation.fromJson(JsonMap json) => ToolLocation(
    path: jsonString(json, 'path'),
    line: jsonIntOrNull(json, 'line'),
  );

  final String path;
  final int? line;

  JsonMap toJson() => {'path': path, ...withOptional({}, 'line', line)};
}
