import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';

import 'discovery.dart';

/// 工作流引擎：按步骤顺序创建会话，支持人工审核节点与实时运行事件。
class WorkflowEngine {
  WorkflowEngine({required this.host, String? storePath, int Function()? now})
    : _storePath =
          storePath ?? '${athenaHome()}${Platform.pathSeparator}workflows.json',
      _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final AgentHost host;
  final String _storePath;
  final int Function() _now;
  final Map<String, WorkflowDefinition> _definitions = {};
  final Map<String, WorkflowRun> _runs = {};
  final Map<String, String> _sessionRuns = {};
  final StreamController<WorkflowRun> _updates =
      StreamController<WorkflowRun>.broadcast();
  StreamSubscription<HostEvent>? _hostSubscription;
  bool _closed = false;
  int _sequence = 0;
  int _runSequence = 0;

  /// 运行状态变化事件，供 daemon 广播给客户端。
  Stream<WorkflowRun> get updates => _updates.stream;

  List<WorkflowDefinition> listDefinitions() {
    final items = _definitions.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return items;
  }

  List<WorkflowRun> listRuns() {
    final items = _runs.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  Future<void> load() async {
    _definitions.clear();
    final file = File(_storePath);
    if (!await file.exists()) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      final map = jsonValueMap(decoded, 'workflows.json');
      final items = jsonListOrNull(map, 'workflows') ?? const [];
      for (final item in items) {
        final definition = WorkflowDefinition.fromJson(
          jsonValueMap(item, r'$.workflows[]'),
        );
        _definitions[definition.id] = definition;
      }
    } on Object {
      // 文件损坏时按空列表处理。
    }
  }

  void start() {
    _hostSubscription ??= host.events.listen(_onHostEvent);
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _hostSubscription?.cancel();
    await _updates.close();
  }

  Future<WorkflowDefinition> create(WorkflowCreateParams params) async {
    final name = params.name.trim();
    if (name.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '工作流名称不能为空');
    }
    _validateSteps(params.steps);
    final now = _now();
    final id = 'w-${now.toRadixString(36)}-${++_sequence}';
    final definition = WorkflowDefinition(
      id: id,
      name: name,
      description: params.description?.trim(),
      agentId: params.agentId,
      projectPath: params.projectPath,
      steps: params.steps,
      createdAt: now,
      updatedAt: now,
    );
    _definitions[id] = definition;
    await _persist();
    return definition;
  }

  Future<WorkflowDefinition> update(WorkflowUpdateParams params) async {
    final existing = _requireDefinition(params.id);
    final name = params.name?.trim();
    if (name != null && name.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '工作流名称不能为空');
    }
    if (params.steps != null) _validateSteps(params.steps!);
    final updated = existing.copyWith(
      name: name,
      description: params.description,
      agentId: params.agentId,
      projectPath: params.projectPath,
      steps: params.steps,
      updatedAt: _now(),
    );
    _definitions[updated.id] = updated;
    await _persist();
    return updated;
  }

  Future<void> delete(String id) async {
    _requireDefinition(id);
    _definitions.remove(id);
    await _persist();
  }

  /// 启动一次新的工作流运行。
  Future<WorkflowRun> runWorkflow(String workflowId) async {
    final definition = _requireDefinition(workflowId);
    if (definition.steps.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '工作流没有步骤');
    }
    final now = _now();
    final id = 'wr-${now.toRadixString(36)}-${++_runSequence}';
    final steps = <WorkflowStepRun>[
      for (var index = 0; index < definition.steps.length; index++)
        WorkflowStepRun(
          stepId: definition.steps[index].id,
          title: definition.steps[index].title,
          prompt: definition.steps[index].prompt,
          review: definition.steps[index].review,
          sessionId: null,
          status: index == 0 ? 'running' : 'pending',
          startedAt: index == 0 ? now : null,
          finishedAt: null,
        ),
    ];
    final run = WorkflowRun(
      id: id,
      workflowId: definition.id,
      name: definition.name,
      agentId: definition.agentId,
      projectPath: definition.projectPath,
      status: WorkflowRunStatus.running,
      currentStepIndex: 0,
      steps: steps,
      createdAt: now,
      updatedAt: now,
      error: null,
    );
    _runs[id] = run;
    _emit(run);
    await _launchStep(id, 0);
    return _runs[id] ?? run;
  }

  /// 审核等待中的步骤：通过后继续下一步，拒绝则终止运行。
  Future<WorkflowRun> approve(String runId, {required bool approved}) async {
    final run = _runs[runId];
    if (run == null) {
      throw HostException(
        PortErrorCode.notFound,
        'No such workflow run: $runId',
      );
    }
    if (run.status != WorkflowRunStatus.waitingReview) {
      throw const HostException(PortErrorCode.busy, '当前没有等待审核的步骤');
    }
    final now = _now();
    final index = run.currentStepIndex;
    final step = run.steps[index];
    final steps = List<WorkflowStepRun>.of(run.steps);
    if (!approved) {
      steps[index] = step.copyWith(status: 'rejected', finishedAt: now);
      final updated = run.copyWith(
        status: WorkflowRunStatus.cancelled,
        steps: steps,
        updatedAt: now,
        error: '审核未通过：${step.title}',
      );
      _runs[runId] = updated;
      _emit(updated);
      return updated;
    }
    steps[index] = step.copyWith(status: 'completed', finishedAt: now);
    _runs[runId] = run.copyWith(steps: steps, updatedAt: now);
    await _advance(runId);
    return _runs[runId]!;
  }

  void _onHostEvent(HostEvent event) {
    if (event is! SessionPatchesEvent) return;
    final runId = _sessionRuns[event.batch.sessionId];
    if (runId == null) return;
    TurnEndEntry? turnEnd;
    for (final patch in event.batch.patches) {
      if (patch is EntryAddPatch && patch.entry is TurnEndEntry) {
        turnEnd = patch.entry as TurnEndEntry;
        break;
      }
    }
    if (turnEnd == null) return;
    unawaited(_finishTurn(runId, event.batch.sessionId, turnEnd));
  }

  Future<void> _finishTurn(
    String runId,
    String sessionId,
    TurnEndEntry turnEnd,
  ) async {
    final run = _runs[runId];
    if (run == null || run.status != WorkflowRunStatus.running) return;
    final index = run.currentStepIndex;
    final step = run.steps[index];
    if (step.sessionId != sessionId || step.status != 'running') return;
    _sessionRuns.remove(sessionId);
    final now = _now();
    final steps = List<WorkflowStepRun>.of(run.steps);
    if (turnEnd.stopReason == StopReason.cancelled) {
      steps[index] = step.copyWith(status: 'failed', finishedAt: now);
      final failed = run.copyWith(
        status: WorkflowRunStatus.failed,
        steps: steps,
        updatedAt: now,
        error: '步骤「${step.title}」被取消',
      );
      _runs[runId] = failed;
      _emit(failed);
      return;
    }
    steps[index] = step.copyWith(
      status: step.review ? 'waiting_review' : 'completed',
      finishedAt: step.review ? null : now,
    );
    final updated = run.copyWith(
      steps: steps,
      updatedAt: now,
      status: step.review
          ? WorkflowRunStatus.waitingReview
          : WorkflowRunStatus.running,
    );
    _runs[runId] = updated;
    _emit(updated);
    if (!step.review) await _advance(runId);
  }

  Future<void> _advance(String runId) async {
    final run = _runs[runId];
    if (run == null) return;
    final nextIndex = run.currentStepIndex + 1;
    final now = _now();
    if (nextIndex >= run.steps.length) {
      final completed = run.copyWith(
        status: WorkflowRunStatus.completed,
        updatedAt: now,
      );
      _runs[runId] = completed;
      _emit(completed);
      return;
    }
    final steps = List<WorkflowStepRun>.of(run.steps);
    steps[nextIndex] = steps[nextIndex].copyWith(
      status: 'running',
      startedAt: now,
    );
    _runs[runId] = run.copyWith(
      currentStepIndex: nextIndex,
      status: WorkflowRunStatus.running,
      steps: steps,
      updatedAt: now,
    );
    _emit(_runs[runId]!);
    await _launchStep(runId, nextIndex);
  }

  Future<void> _launchStep(String runId, int index) async {
    final run = _runs[runId];
    if (run == null) return;
    final step = run.steps[index];
    try {
      final summary = await host.createSession(
        SessionsCreateParams(
          agentId: run.agentId,
          projectPath: run.projectPath,
          title: '${run.name} · ${step.title}',
        ),
      );
      final current = _runs[runId];
      if (current == null) return;
      if (summary.status != SessionStatus.ready) {
        await _failStep(
          runId,
          index,
          summary.error ?? 'Agent 启动失败',
          sessionId: summary.id,
        );
        return;
      }
      final steps = List<WorkflowStepRun>.of(current.steps);
      steps[index] = steps[index].copyWith(sessionId: summary.id);
      _runs[runId] = current.copyWith(steps: steps, updatedAt: _now());
      _sessionRuns[summary.id] = runId;
      _emit(_runs[runId]!);
      await host.prompt(summary.id, [TextUserContent(text: step.prompt)]);
    } on Object catch (error) {
      await _failStep(runId, index, formatPortErrorMessage(error));
    }
  }

  Future<void> _failStep(
    String runId,
    int index,
    String message, {
    String? sessionId,
  }) async {
    final run = _runs[runId];
    if (run == null) return;
    final now = _now();
    final steps = List<WorkflowStepRun>.of(run.steps);
    steps[index] = steps[index].copyWith(
      status: 'failed',
      finishedAt: now,
      sessionId: sessionId,
    );
    final failed = run.copyWith(
      status: WorkflowRunStatus.failed,
      steps: steps,
      updatedAt: now,
      error: '步骤「${steps[index].title}」失败：$message',
    );
    _runs[runId] = failed;
    _emit(failed);
  }

  void _validateSteps(List<WorkflowStep> steps) {
    if (steps.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '工作流至少需要一个步骤');
    }
    final ids = <String>{};
    for (final step in steps) {
      if (step.id.trim().isEmpty ||
          step.title.trim().isEmpty ||
          step.prompt.trim().isEmpty) {
        throw const HostException(
          PortErrorCode.invalidParams,
          '每个步骤都需要 id、标题和提示词',
        );
      }
      if (!ids.add(step.id)) {
        throw const HostException(PortErrorCode.invalidParams, '步骤 id 不能重复');
      }
    }
  }

  WorkflowDefinition _requireDefinition(String id) {
    final definition = _definitions[id];
    if (definition == null) {
      throw HostException(PortErrorCode.notFound, 'No such workflow: $id');
    }
    return definition;
  }

  void _emit(WorkflowRun run) {
    if (_closed) return;
    _updates.add(run);
  }

  Future<void> _persist() async {
    final file = File(_storePath);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp-$pid');
    await temporary.writeAsString(
      jsonEncode({
        'workflows': listDefinitions()
            .map((definition) => definition.toJson())
            .toList(),
      }),
    );
    await temporary.rename(file.path);
  }
}
