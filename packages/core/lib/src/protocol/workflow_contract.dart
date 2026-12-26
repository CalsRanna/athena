/// 可视化工作流契约：多步会话流程，步骤可设人工审核节点。
library;

import 'json.dart';

/// 工作流中的一个步骤。
class WorkflowStep {
  const WorkflowStep({
    required this.id,
    required this.title,
    required this.prompt,
    this.review = false,
  });

  factory WorkflowStep.fromJson(JsonMap json) => WorkflowStep(
    id: jsonString(json, 'id'),
    title: jsonString(json, 'title'),
    prompt: jsonString(json, 'prompt'),
    review: json['review'] == true,
  );

  final String id;
  final String title;
  final String prompt;

  /// 为 true 时该步骤执行完等待人工审核通过后才继续下一步。
  final bool review;

  JsonMap toJson() => {
    'id': id,
    'title': title,
    'prompt': prompt,
    if (review) 'review': true,
  };
}

/// 一份工作流定义。
class WorkflowDefinition {
  const WorkflowDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.agentId,
    required this.projectPath,
    required this.steps,
    required this.createdAt,
    required this.updatedAt,
  });

  factory WorkflowDefinition.fromJson(JsonMap json) => WorkflowDefinition(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    description: jsonStringOrNull(json, 'description'),
    agentId: jsonString(json, 'agentId'),
    projectPath: jsonStringOrNull(json, 'projectPath'),
    steps: [
      for (final item in jsonList(json, 'steps'))
        WorkflowStep.fromJson(jsonValueMap(item, r'$.steps[]')),
    ],
    createdAt: jsonInt(json, 'createdAt'),
    updatedAt: jsonInt(json, 'updatedAt'),
  );

  final String id;
  final String name;
  final String? description;
  final String agentId;
  final String? projectPath;
  final List<WorkflowStep> steps;
  final int createdAt;
  final int updatedAt;

  WorkflowDefinition copyWith({
    String? name,
    String? description,
    String? agentId,
    String? projectPath,
    List<WorkflowStep>? steps,
    int? updatedAt,
  }) => WorkflowDefinition(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    agentId: agentId ?? this.agentId,
    projectPath: projectPath ?? this.projectPath,
    steps: steps ?? this.steps,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  JsonMap toJson() => {
    'id': id,
    'name': name,
    ...withOptional({}, 'description', description),
    'agentId': agentId,
    ...withOptional({}, 'projectPath', projectPath),
    'steps': steps.map((step) => step.toJson()).toList(),
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

/// 工作流运行状态。
enum WorkflowRunStatus {
  running('running'),
  waitingReview('waiting_review'),
  completed('completed'),
  failed('failed'),
  cancelled('cancelled');

  const WorkflowRunStatus(this.wireName);

  final String wireName;

  static WorkflowRunStatus fromWire(String value) => switch (value) {
    'running' => running,
    'waiting_review' => waitingReview,
    'completed' => completed,
    'failed' => failed,
    'cancelled' => cancelled,
    _ => throw FormatException('Unknown workflow run status: $value'),
  };
}

/// 运行中的单个步骤。
class WorkflowStepRun {
  const WorkflowStepRun({
    required this.stepId,
    required this.title,
    required this.prompt,
    required this.review,
    required this.sessionId,
    required this.status,
    required this.startedAt,
    required this.finishedAt,
  });

  factory WorkflowStepRun.fromJson(JsonMap json) => WorkflowStepRun(
    stepId: jsonString(json, 'stepId'),
    title: jsonString(json, 'title'),
    prompt: jsonString(json, 'prompt'),
    review: json['review'] == true,
    sessionId: jsonStringOrNull(json, 'sessionId'),
    status: jsonString(json, 'status'),
    startedAt: jsonIntOrNull(json, 'startedAt'),
    finishedAt: jsonIntOrNull(json, 'finishedAt'),
  );

  final String stepId;
  final String title;
  final String prompt;
  final bool review;
  final String? sessionId;

  /// pending / running / waiting_review / completed / rejected / failed。
  final String status;
  final int? startedAt;
  final int? finishedAt;

  WorkflowStepRun copyWith({
    String? sessionId,
    String? status,
    int? startedAt,
    int? finishedAt,
  }) => WorkflowStepRun(
    stepId: stepId,
    title: title,
    prompt: prompt,
    review: review,
    sessionId: sessionId ?? this.sessionId,
    status: status ?? this.status,
    startedAt: startedAt ?? this.startedAt,
    finishedAt: finishedAt ?? this.finishedAt,
  );

  JsonMap toJson() => {
    'stepId': stepId,
    'title': title,
    'prompt': prompt,
    if (review) 'review': true,
    ...withOptional({}, 'sessionId', sessionId),
    'status': status,
    ...withOptional({}, 'startedAt', startedAt),
    ...withOptional({}, 'finishedAt', finishedAt),
  };
}

/// 一次工作流运行。
class WorkflowRun {
  const WorkflowRun({
    required this.id,
    required this.workflowId,
    required this.name,
    required this.agentId,
    required this.projectPath,
    required this.status,
    required this.currentStepIndex,
    required this.steps,
    required this.createdAt,
    required this.updatedAt,
    required this.error,
  });

  factory WorkflowRun.fromJson(JsonMap json) => WorkflowRun(
    id: jsonString(json, 'id'),
    workflowId: jsonString(json, 'workflowId'),
    name: jsonString(json, 'name'),
    agentId: jsonString(json, 'agentId'),
    projectPath: jsonStringOrNull(json, 'projectPath'),
    status: WorkflowRunStatus.fromWire(jsonString(json, 'status')),
    currentStepIndex: jsonInt(json, 'currentStepIndex'),
    steps: [
      for (final item in jsonList(json, 'steps'))
        WorkflowStepRun.fromJson(jsonValueMap(item, r'$.steps[]')),
    ],
    createdAt: jsonInt(json, 'createdAt'),
    updatedAt: jsonInt(json, 'updatedAt'),
    error: jsonStringOrNull(json, 'error'),
  );

  final String id;
  final String workflowId;
  final String name;
  final String agentId;
  final String? projectPath;
  final WorkflowRunStatus status;
  final int currentStepIndex;
  final List<WorkflowStepRun> steps;
  final int createdAt;
  final int updatedAt;
  final String? error;

  WorkflowRun copyWith({
    WorkflowRunStatus? status,
    int? currentStepIndex,
    List<WorkflowStepRun>? steps,
    int? updatedAt,
    String? error,
  }) => WorkflowRun(
    id: id,
    workflowId: workflowId,
    name: name,
    agentId: agentId,
    projectPath: projectPath,
    status: status ?? this.status,
    currentStepIndex: currentStepIndex ?? this.currentStepIndex,
    steps: steps ?? this.steps,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    error: error ?? this.error,
  );

  JsonMap toJson() => {
    'id': id,
    'workflowId': workflowId,
    'name': name,
    'agentId': agentId,
    ...withOptional({}, 'projectPath', projectPath),
    'status': status.wireName,
    'currentStepIndex': currentStepIndex,
    'steps': steps.map((step) => step.toJson()).toList(),
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    ...withOptional({}, 'error', error),
  };
}

/// `workflows.create` 参数。
class WorkflowCreateParams {
  const WorkflowCreateParams({
    required this.name,
    this.description,
    required this.agentId,
    this.projectPath,
    required this.steps,
  });

  factory WorkflowCreateParams.fromJson(JsonMap json) => WorkflowCreateParams(
    name: jsonString(json, 'name'),
    description: jsonStringOrNull(json, 'description'),
    agentId: jsonString(json, 'agentId'),
    projectPath: jsonStringOrNull(json, 'projectPath'),
    steps: [
      for (final item in jsonList(json, 'steps'))
        WorkflowStep.fromJson(jsonValueMap(item, r'$.steps[]')),
    ],
  );

  final String name;
  final String? description;
  final String agentId;
  final String? projectPath;
  final List<WorkflowStep> steps;

  JsonMap toJson() => {
    'name': name,
    ...withOptional({}, 'description', description),
    'agentId': agentId,
    ...withOptional({}, 'projectPath', projectPath),
    'steps': steps.map((step) => step.toJson()).toList(),
  };
}

/// `workflows.update` 参数：只修改提供的字段。
class WorkflowUpdateParams {
  const WorkflowUpdateParams({
    required this.id,
    this.name,
    this.description,
    this.agentId,
    this.projectPath,
    this.steps,
  });

  factory WorkflowUpdateParams.fromJson(JsonMap json) => WorkflowUpdateParams(
    id: jsonString(json, 'id'),
    name: jsonStringOrNull(json, 'name'),
    description: jsonStringOrNull(json, 'description'),
    agentId: jsonStringOrNull(json, 'agentId'),
    projectPath: jsonStringOrNull(json, 'projectPath'),
    steps: json['steps'] == null
        ? null
        : [
            for (final item in jsonList(json, 'steps'))
              WorkflowStep.fromJson(jsonValueMap(item, r'$.steps[]')),
          ],
  );

  final String id;
  final String? name;
  final String? description;
  final String? agentId;
  final String? projectPath;
  final List<WorkflowStep>? steps;

  JsonMap toJson() => {
    'id': id,
    ...withOptional({}, 'name', name),
    ...withOptional({}, 'description', description),
    ...withOptional({}, 'agentId', agentId),
    ...withOptional({}, 'projectPath', projectPath),
    ...withOptional({}, 'steps', steps?.map((step) => step.toJson()).toList()),
  };
}

/// `workflows.delete` 参数。
class WorkflowIdParams {
  const WorkflowIdParams({required this.id});

  factory WorkflowIdParams.fromJson(JsonMap json) =>
      WorkflowIdParams(id: jsonString(json, 'id'));

  final String id;

  JsonMap toJson() => {'id': id};
}

/// `workflows.run` 参数。
class WorkflowRunParams {
  const WorkflowRunParams({required this.workflowId});

  factory WorkflowRunParams.fromJson(JsonMap json) =>
      WorkflowRunParams(workflowId: jsonString(json, 'workflowId'));

  final String workflowId;

  JsonMap toJson() => {'workflowId': workflowId};
}

/// `workflows.approve` 参数：审核等待中的步骤。
class WorkflowApproveParams {
  const WorkflowApproveParams({required this.runId, required this.approved});

  factory WorkflowApproveParams.fromJson(JsonMap json) => WorkflowApproveParams(
    runId: jsonString(json, 'runId'),
    approved: jsonBool(json, 'approved'),
  );

  final String runId;
  final bool approved;

  JsonMap toJson() => {'runId': runId, 'approved': approved};
}
