import 'dart:async';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/src/daemon_client.dart';
import 'package:athena_desktop/src/workbench_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeConnection implements DaemonConnection {
  final _events = StreamController<HostEvent>.broadcast();
  final _closed = StreamController<void>.broadcast();
  final List<(String, Object?)> requests = [];
  final Map<String, Object? Function(Object? params)> handlers = {};
  bool connected = false;
  DaemonEndpoint? endpoint;

  @override
  Stream<HostEvent> get events => _events.stream;

  @override
  Stream<void> get onClosed => _closed.stream;

  @override
  bool get isConnected => connected;

  @override
  Future<void> connect(DaemonEndpoint endpoint) async {
    this.endpoint = endpoint;
    connected = true;
  }

  @override
  Future<Object?> request(String method, Object? params) async {
    requests.add((method, params));
    final handler = handlers[method];
    if (handler == null) throw StateError('Unhandled method: $method');
    return handler(params);
  }

  @override
  Future<void> close() async {
    connected = false;
  }

  void emit(HostEvent event) => _events.add(event);

  void emitClosed() => _closed.add(null);

  Future<void> dispose() async {
    await _events.close();
    await _closed.close();
  }
}

const _endpoint = DaemonEndpoint(
  host: '127.0.0.1',
  port: 4567,
  token: 'token',
  pid: 1,
);

SessionSummary _summary({
  String id = 's1',
  String? title,
  SessionStatus status = SessionStatus.ready,
  SessionAttention attention = SessionAttention.none,
  int permissionCount = 0,
}) => SessionSummary(
  id: id,
  agentId: 'fake',
  projectPath: '/tmp/project',
  scratch: false,
  title: title,
  status: status,
  attention: attention,
  permissionCount: permissionCount,
  createdAt: 1,
  updatedAt: 1,
  parentId: null,
  origin: SessionOrigin.user,
  description: null,
  missing: false,
  branch: null,
  pinnedAt: null,
  archivedAt: null,
  acpSessionId: null,
  model: null,
);

SessionSnapshot _snapshot({
  String id = 's1',
  String? title,
  SessionStatus status = SessionStatus.ready,
  List<ThreadEntry> entries = const [],
  int seq = 0,
}) => SessionSnapshot(
  session: SessionView(
    id: id,
    agentId: 'fake',
    projectPath: '/tmp/project',
    acpSessionId: null,
    status: status,
    title: title,
    error: null,
    turnStartedAt: null,
    turnStartUsed: null,
    createdAt: 1,
    updatedAt: 1,
    parentId: null,
    origin: SessionOrigin.user,
    queuePaused: false,
  ),
  entries: entries,
  seq: seq,
  epoch: 'epoch-1',
  older: null,
  plan: null,
);

void main() {
  late _FakeConnection connection;

  setUp(() {
    connection = _FakeConnection();
    connection.handlers[HostMethods.agentsList] = (_) => [
      const AgentInfo(id: 'fake', name: 'Fake Agent', available: true).toJson(),
      const AgentInfo(
        id: 'claude-code',
        name: 'Claude Code',
        available: true,
        executable: 'claude',
      ).toJson(),
      const AgentInfo(
        id: 'codex',
        name: 'Codex',
        available: false,
        executable: 'codex',
      ).toJson(),
    ];
  });

  tearDown(() => connection.dispose());

  WorkbenchController createController() => WorkbenchController(
    connection: connection,
    locateDaemon: () async => _endpoint,
  );

  test('connects, lists sessions and selects the latest one', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => [
      _summary(id: 's1', title: 'first').toJson(),
      _summary(id: 's2', title: 'second').toJson(),
    ];
    connection.handlers[HostMethods.sessionsOpen] = (params) =>
        _snapshot(id: (params! as Map)['sessionId'] as String).toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    expect(connection.endpoint?.port, 4567);
    expect(controller.connectionState, WorkbenchConnectionState.connected);
    expect(controller.sessions, hasLength(2));
    expect(controller.selectedSessionId, 's2');
    expect(controller.snapshot?.session.id, 's2');
  });

  test('reports locator errors and can retry', () async {
    var attempts = 0;
    final controller = WorkbenchController(
      connection: connection,
      locateDaemon: () async {
        attempts += 1;
        if (attempts == 1) throw StateError('daemon missing');
        return _endpoint;
      },
    );
    addTearDown(controller.dispose);
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];

    await controller.start();
    expect(controller.connectionState, WorkbenchConnectionState.error);
    expect(controller.connectionError, contains('daemon missing'));

    await controller.retry();
    expect(controller.connectionState, WorkbenchConnectionState.connected);
  });

  test('creates a session and sends prompts to it', () async {
    var created = 0;
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    connection.handlers[HostMethods.sessionsCreate] = (_) {
      created += 1;
      return _summary(id: 's$created').toJson();
    };
    connection.handlers[HostMethods.sessionsOpen] = (params) =>
        _snapshot(id: (params! as Map)['sessionId'] as String).toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;
    connection.handlers[HostMethods.sessionsUnwatch] = (_) => null;
    connection.handlers[HostMethods.sessionsPrompt] = (_) => null;

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    expect(controller.snapshot, isNull);

    await controller.createSession();
    expect(controller.selectedSessionId, 's1');
    expect(controller.snapshot?.session.id, 's1');

    await controller.sendPrompt('hello');
    final promptRequest = connection.requests.last;
    expect(promptRequest.$1, HostMethods.sessionsPrompt);
    final params = promptRequest.$2! as Map<String, Object?>;
    expect(params['sessionId'], 's1');
    expect((params['content']! as List).single, {
      'type': 'text',
      'text': 'hello',
    });
  });

  test('first prompt without a session creates one with the prompt', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    connection.handlers[HostMethods.sessionsCreate] = (_) =>
        _summary(id: 's1').toJson();
    connection.handlers[HostMethods.sessionsOpen] = (_) => _snapshot().toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    await controller.sendPrompt('hello');

    final createRequest = connection.requests.firstWhere(
      (request) => request.$1 == HostMethods.sessionsCreate,
    );
    final params = createRequest.$2! as Map<String, Object?>;
    expect(params['prompt'], [
      {'type': 'text', 'text': 'hello'},
    ]);
    expect(controller.selectedSessionId, 's1');
  });

  test('applies patches and summary events to the snapshot', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => [
      _summary(id: 's1').toJson(),
    ];
    var openCalls = 0;
    connection.handlers[HostMethods.sessionsOpen] = (_) {
      openCalls += 1;
      return _snapshot(seq: openCalls == 1 ? 0 : 3).toJson();
    };
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;
    connection.handlers[HostMethods.sessionsUnwatch] = (_) => null;

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    expect(openCalls, 1);

    connection.emit(
      const SessionPatchesEvent(
        batch: PatchBatch(
          sessionId: 's1',
          seq: 1,
          patches: [
            EntryAddPatch(
              entry: UserEntry(
                id: 'e1',
                content: [TextUserContent(text: 'hi')],
              ),
            ),
            SessionUpdatePatch(changes: {'status': 'running', 'title': 'hi'}),
          ],
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.snapshot?.entries.single, isA<UserEntry>());
    expect(controller.snapshot?.session.status, SessionStatus.running);
    expect(controller.isTurnRunning, isTrue);

    connection.emit(
      SessionSummaryEvent(
        summary: _summary(status: SessionStatus.running, title: 'hi'),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.sessions.single.status, SessionStatus.running);
    expect(controller.sessions.single.title, 'hi');

    // seq 跳号触发重新拉取快照。
    connection.emit(
      const SessionPatchesEvent(
        batch: PatchBatch(sessionId: 's1', seq: 3, patches: []),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(openCalls, 2);

    connection.emit(const SessionRemovedEvent(sessionId: 's1'));
    await Future<void>.delayed(Duration.zero);
    expect(controller.sessions, isEmpty);
    expect(controller.selectedSessionId, isNull);
    expect(controller.snapshot, isNull);
  });

  test('surfaces request errors and connection loss', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    connection.handlers[HostMethods.sessionsCreate] = (_) =>
        _summary(id: 's1').toJson();
    connection.handlers[HostMethods.sessionsOpen] = (_) => _snapshot().toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;
    connection.handlers[HostMethods.sessionsPrompt] = (_) {
      throw PortRequestError(
        code: PortErrorCode.busy.wireName,
        message: 'A turn is already running',
      );
    };

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    await controller.createSession();

    await controller.sendPrompt('hello');
    expect(controller.actionError, 'A turn is already running');

    connection.emitClosed();
    await Future<void>.delayed(Duration.zero);
    expect(controller.connectionState, WorkbenchConnectionState.error);
    expect(controller.connectionError, '与 daemon 的连接已断开');
  });

  test('cancels the running turn', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => [
      _summary(id: 's1').toJson(),
    ];
    connection.handlers[HostMethods.sessionsOpen] = (_) => _snapshot().toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;
    connection.handlers[HostMethods.sessionsCancel] = (_) => null;

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    await controller.cancelTurn();
    expect(connection.requests.last.$1, HostMethods.sessionsCancel);
  });

  test('selects the preferred available agent for new sessions', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    connection.handlers[HostMethods.sessionsCreate] = (_) =>
        _summary(id: 's1').toJson();
    connection.handlers[HostMethods.sessionsOpen] = (_) => _snapshot().toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    expect(controller.selectedAgentId, 'claude-code');
    expect(controller.agents, hasLength(3));

    controller.selectAgent('fake');
    await controller.createSession();
    final createRequest = connection.requests.firstWhere(
      (request) => request.$1 == HostMethods.sessionsCreate,
    );
    expect((createRequest.$2! as Map)['agentId'], 'fake');
  });

  test('falls back to fake when no installed agent is preferred', () async {
    connection.handlers[HostMethods.agentsList] = (_) => [
      const AgentInfo(
        id: 'claude-code',
        name: 'Claude Code',
        available: false,
      ).toJson(),
      const AgentInfo(id: 'fake', name: 'Fake Agent', available: true).toJson(),
    ];
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    expect(controller.selectedAgentId, 'fake');
  });

  test('chooses a project folder for new sessions', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    connection.handlers[HostMethods.sessionsCreate] = (_) =>
        _summary(id: 's1').toJson();
    connection.handlers[HostMethods.sessionsOpen] = (_) => _snapshot().toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;

    String? picked = '/repo/project';
    final controller = WorkbenchController(
      connection: connection,
      locateDaemon: () async => _endpoint,
      pickProject: () async => picked,
    );
    addTearDown(controller.dispose);
    await controller.start();

    await controller.chooseProject();
    expect(controller.selectedProjectPath, '/repo/project');
    await controller.createSession();
    final createRequest = connection.requests.firstWhere(
      (request) => request.$1 == HostMethods.sessionsCreate,
    );
    expect(
      (createRequest.$2! as Map<String, Object?>)['projectPath'],
      '/repo/project',
    );

    // 取消选择时保持原值。
    picked = null;
    await controller.chooseProject();
    expect(controller.selectedProjectPath, '/repo/project');

    controller.clearProject();
    expect(controller.selectedProjectPath, isNull);
    await controller.createSession();
    final latestCreate = connection.requests.lastWhere(
      (request) => request.$1 == HostMethods.sessionsCreate,
    );
    final params = latestCreate.$2! as Map<String, Object?>;
    expect(params.containsKey('projectPath'), isTrue);
    expect(params['projectPath'], isNull);
  });

  test(
    'opens multiple sessions in separate panes and routes patches',
    () async {
      connection.handlers[HostMethods.sessionsList] = (_) => [
        _summary(id: 's1', title: 'first').toJson(),
        _summary(id: 's2', title: 'second').toJson(),
      ];
      connection.handlers[HostMethods.sessionsOpen] = (params) =>
          _snapshot(id: (params! as Map)['sessionId'] as String).toJson();
      connection.handlers[HostMethods.sessionsWatch] = (_) => null;
      connection.handlers[HostMethods.sessionsUnwatch] = (_) => null;

      final controller = createController();
      addTearDown(controller.dispose);
      await controller.start();
      expect(controller.panes, hasLength(1));
      expect(controller.selectedSessionId, 's2');

      await controller.addPane();
      expect(controller.panes, hasLength(2));
      expect(controller.selectedSessionId, isNull);

      await controller.selectSession('s1');
      expect(controller.panes, hasLength(2));
      expect(controller.selectedSessionId, 's1');
      expect(controller.snapshot?.session.id, 's1');

      controller.activatePane('p1');
      expect(controller.snapshot?.session.id, 's2');

      connection.emit(
        const SessionPatchesEvent(
          batch: PatchBatch(
            sessionId: 's1',
            seq: 1,
            patches: [
              EntryAddPatch(
                entry: UserEntry(
                  id: 'e1',
                  content: [TextUserContent(text: 'hi')],
                ),
              ),
            ],
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      final s1Pane = controller.panes.firstWhere(
        (pane) => pane.sessionId == 's1',
      );
      expect(s1Pane.key, 'p2');
      expect(s1Pane.snapshot?.entries, hasLength(1));
      expect(controller.snapshot?.entries, isEmpty);

      // 选择已经打开的会话会切到那个窗格，而不是重复打开。
      await controller.selectSession('s2');
      expect(controller.activePaneKey, 'p1');
      expect(
        controller.panes.where((pane) => pane.sessionId == 's2'),
        hasLength(1),
      );

      controller.closePane('p2');
      expect(controller.panes, hasLength(1));
      expect(controller.selectedSessionId, 's2');
    },
  );

  test('notifies for background sessions waiting or finished', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => [
      _summary(id: 's1', title: 'first').toJson(),
      _summary(id: 's2', title: 'second').toJson(),
    ];
    connection.handlers[HostMethods.sessionsOpen] = (params) =>
        _snapshot(id: (params! as Map)['sessionId'] as String).toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    expect(controller.selectedSessionId, 's2');

    // 活动会话的状态变化不打扰。
    for (final status in [SessionStatus.running, SessionStatus.ready]) {
      connection.emit(
        SessionSummaryEvent(
          summary: _summary(id: 's2', title: 'second', status: status),
        ),
      );
    }
    await Future<void>.delayed(Duration.zero);
    expect(controller.notice, isNull);

    // 后台会话运行结束后通知。
    connection.emit(
      SessionSummaryEvent(
        summary: _summary(
          id: 's1',
          title: 'first',
          status: SessionStatus.running,
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.notice, isNull);
    connection.emit(
      SessionSummaryEvent(
        summary: _summary(id: 's1', title: 'first'),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.notice?.sessionId, 's1');
    expect(controller.notice?.message, contains('已完成'));

    // 查看通知会切换到对应会话并清除通知。
    await controller.openNotice();
    expect(controller.notice, isNull);
    expect(controller.selectedSessionId, 's1');

    // 后台会话等待授权时通知。
    connection.emit(
      SessionSummaryEvent(
        summary: _summary(
          id: 's2',
          title: 'second',
          status: SessionStatus.running,
        ),
      ),
    );
    connection.emit(
      SessionSummaryEvent(
        summary: _summary(
          id: 's2',
          title: 'second',
          status: SessionStatus.awaitingPermission,
          attention: SessionAttention.permission,
          permissionCount: 1,
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.notice?.sessionId, 's2');
    expect(controller.notice?.message, contains('等待你的授权'));

    controller.dismissNotice();
    expect(controller.notice, isNull);
  });

  test('forks the current session into a new pane', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => [
      _summary(id: 's1', title: 'first').toJson(),
    ];
    connection.handlers[HostMethods.sessionsOpen] = (params) =>
        _snapshot(id: (params! as Map)['sessionId'] as String).toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;
    connection.handlers[HostMethods.sessionsFork] = (params) {
      expect((params! as Map)['sessionId'], 's1');
      return _summary(id: 's2', title: 'first').toJson();
    };

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    expect(controller.selectedSessionId, 's1');

    await controller.forkSession();
    expect(
      connection.requests.where(
        (request) => request.$1 == HostMethods.sessionsFork,
      ),
      hasLength(1),
    );
    expect(controller.panes, hasLength(2));
    expect(controller.selectedSessionId, 's2');
    expect(controller.snapshot?.session.id, 's2');
  });

  test('hands off the current session to another agent', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => [
      _summary(id: 's1', title: 'first').toJson(),
    ];
    connection.handlers[HostMethods.sessionsOpen] = (params) =>
        _snapshot(id: (params! as Map)['sessionId'] as String).toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;
    connection.handlers[HostMethods.sessionsHandoff] = (params) {
      final map = params! as Map;
      expect(map['sessionId'], 's1');
      expect(map['agentId'], 'codex');
      return _summary(id: 's2', title: 'first').toJson();
    };

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    await controller.handoffSession('codex');
    expect(
      connection.requests.where(
        (request) => request.$1 == HostMethods.sessionsHandoff,
      ),
      hasLength(1),
    );
    expect(controller.panes, hasLength(2));
    expect(controller.selectedSessionId, 's2');
  });

  test('routes workspace panel requests to the active session', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => [
      _summary(id: 's1', title: 'first').toJson(),
    ];
    connection.handlers[HostMethods.sessionsOpen] = (_) => _snapshot().toJson();
    connection.handlers[HostMethods.sessionsWatch] = (_) => null;
    connection.handlers[HostMethods.filesList] = (params) {
      expect((params! as Map)['sessionId'], 's1');
      expect((params as Map)['path'], 'lib');
      return [
        const WorkspaceFile(
          name: 'main.dart',
          path: 'lib/main.dart',
          isDirectory: false,
        ).toJson(),
      ];
    };
    connection.handlers[HostMethods.filesRead] = (_) => const FileReadResult(
      path: 'lib/main.dart',
      text: 'void main() {}',
    ).toJson();
    connection.handlers[HostMethods.filesWrite] = (_) => null;
    connection.handlers[HostMethods.filesSearch] = (_) => [
      const FileSearchMatch(
        path: 'lib/main.dart',
        line: 1,
        text: 'main',
      ).toJson(),
    ];
    connection.handlers[HostMethods.gitStatus] = (_) => const GitStatusResult(
      isRepo: true,
      branch: 'main',
      changes: [GitChange(path: 'a.txt', status: ' M')],
    ).toJson();
    connection.handlers[HostMethods.gitDiff] = (_) =>
        const GitDiffResult(diff: '+changed').toJson();
    connection.handlers[HostMethods.gitPr] = (_) => null;
    connection.handlers[HostMethods.terminalRun] = (params) {
      expect((params! as Map)['command'], 'echo hi');
      return const TerminalRunResult(exitCode: 0, output: 'hi\n').toJson();
    };
    connection.handlers[HostMethods.sessionsSideQuestion] = (_) =>
        const SideQuestionResult(answer: 'because').toJson();

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    final files = await controller.listFiles('lib');
    expect(files.single.path, 'lib/main.dart');
    final file = await controller.readFile('lib/main.dart');
    expect(file.text, 'void main() {}');
    await controller.writeFile('lib/main.dart', 'updated');
    final writeRequest = connection.requests.lastWhere(
      (request) => request.$1 == HostMethods.filesWrite,
    );
    expect((writeRequest.$2! as Map)['text'], 'updated');
    final matches = await controller.searchFiles('main');
    expect(matches.single.line, 1);
    final status = await controller.gitStatus();
    expect(status.branch, 'main');
    expect(status.changes.single.path, 'a.txt');
    final diff = await controller.gitDiff(path: 'a.txt');
    expect(diff.diff, '+changed');
    expect(await controller.gitPullRequest(), isNull);
    final terminal = await controller.runTerminal('echo hi');
    expect(terminal.output, 'hi\n');
    final side = await controller.sideQuestion('why');
    expect(side.answer, 'because');
  });

  test('manages routines through the daemon', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    final routine = Routine(
      id: 'r-1',
      name: '巡检',
      prompt: '检查仓库',
      schedule: const RoutineSchedule.every(minutes: 15),
      agentId: 'fake',
      projectPath: null,
      enabled: true,
      createdAt: 1,
      updatedAt: 1,
      lastRunAt: null,
      nextRunAt: 1000,
      lastError: null,
    );
    connection.handlers[HostMethods.routinesList] = (_) => [routine.toJson()];
    connection.handlers[HostMethods.routinesCreate] = (params) {
      expect((params! as Map)['name'], '巡检');
      return routine.toJson();
    };
    connection.handlers[HostMethods.routinesUpdate] = (params) {
      final map = params! as Map;
      expect(map['id'], 'r-1');
      expect(map['enabled'], isFalse);
      return routine.copyWith(enabled: false, updatedAt: 2).toJson();
    };
    connection.handlers[HostMethods.routinesDelete] = (_) => null;
    connection.handlers[HostMethods.routinesRun] = (_) =>
        _summary(id: 's9', title: '巡检').toJson();

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    expect((await controller.listRoutines()).single.id, 'r-1');
    final created = await controller.createRoutine(
      const RoutineCreateParams(
        name: '巡检',
        prompt: '检查仓库',
        schedule: RoutineSchedule.every(minutes: 15),
        agentId: 'fake',
      ),
    );
    expect(created.id, 'r-1');
    final updated = await controller.updateRoutine(
      const RoutineUpdateParams(id: 'r-1', enabled: false),
    );
    expect(updated.enabled, isFalse);
    final summary = await controller.runRoutine('r-1');
    expect(summary.id, 's9');
    expect(controller.sessions.any((item) => item.id == 's9'), isTrue);
    await controller.deleteRoutine('r-1');
    expect(
      connection.requests.where(
        (request) => request.$1 == HostMethods.routinesDelete,
      ),
      hasLength(1),
    );
  });

  test('manages workflows and tracks run events', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    const definition = WorkflowDefinition(
      id: 'w-1',
      name: '发布流程',
      description: null,
      agentId: 'fake',
      projectPath: null,
      steps: [WorkflowStep(id: 'a', title: '检查', prompt: '检查代码', review: true)],
      createdAt: 1,
      updatedAt: 1,
    );
    const waiting = WorkflowRun(
      id: 'wr-1',
      workflowId: 'w-1',
      name: '发布流程',
      agentId: 'fake',
      projectPath: null,
      status: WorkflowRunStatus.waitingReview,
      currentStepIndex: 0,
      steps: [
        WorkflowStepRun(
          stepId: 'a',
          title: '检查',
          prompt: '检查代码',
          review: true,
          sessionId: 's1',
          status: 'waiting_review',
          startedAt: 1,
          finishedAt: null,
        ),
      ],
      createdAt: 1,
      updatedAt: 2,
      error: null,
    );
    final completed = waiting.copyWith(status: WorkflowRunStatus.completed);
    connection.handlers[HostMethods.workflowsList] = (_) => [
      definition.toJson(),
    ];
    connection.handlers[HostMethods.workflowsCreate] = (_) =>
        definition.toJson();
    connection.handlers[HostMethods.workflowsDelete] = (_) => null;
    connection.handlers[HostMethods.workflowsRunsList] = (_) => [
      waiting.toJson(),
    ];
    connection.handlers[HostMethods.workflowsRun] = (_) => waiting.toJson();
    connection.handlers[HostMethods.workflowsApprove] = (params) {
      expect((params! as Map)['approved'], isTrue);
      return completed.toJson();
    };

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    expect((await controller.listWorkflows()).single.name, '发布流程');
    final created = await controller.createWorkflow(
      const WorkflowCreateParams(
        name: '发布流程',
        agentId: 'fake',
        steps: [
          WorkflowStep(id: 'a', title: '检查', prompt: '检查代码', review: true),
        ],
      ),
    );
    expect(created.id, 'w-1');
    final runs = await controller.listWorkflowRuns();
    expect(runs.single.status, WorkflowRunStatus.waitingReview);
    final run = await controller.runWorkflow('w-1');
    expect(run.id, 'wr-1');
    connection.emit(const WorkflowRunEvent(run: waiting));
    await Future<void>.delayed(Duration.zero);
    expect(
      controller.workflowRuns.single.status,
      WorkflowRunStatus.waitingReview,
    );
    final approved = await controller.approveWorkflow('wr-1', approved: true);
    expect(approved.status, WorkflowRunStatus.completed);
    expect(controller.workflowRuns.single.status, WorkflowRunStatus.completed);
    await controller.deleteWorkflow('w-1');
    expect(
      connection.requests.where(
        (request) => request.$1 == HostMethods.workflowsDelete,
      ),
      hasLength(1),
    );
  });

  test('reads usage summary from the daemon', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    connection.handlers[HostMethods.usageSummary] = (_) => const UsageSummary(
      sessionCount: 2,
      turnCount: 3,
      toolCount: 4,
      inputTokens: 120,
      outputTokens: 60,
      cacheReadTokens: 0,
      cacheWriteTokens: 0,
      costUsd: 0.0123,
      models: [
        UsageModelSummary(
          model: 'fake-model',
          inputTokens: 120,
          outputTokens: 60,
          cacheReadTokens: 0,
          cacheWriteTokens: 0,
          costUsd: 0.0123,
        ),
      ],
    ).toJson();

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    final usage = await controller.usageSummary();
    expect(usage.sessionCount, 2);
    expect(usage.turnCount, 3);
    expect(usage.toolCount, 4);
    expect(usage.inputTokens, 120);
    expect(usage.outputTokens, 60);
    expect(usage.costUsd, 0.0123);
    expect(usage.models.single.model, 'fake-model');
  });

  test('manages artifacts through the daemon', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    const version = ArtifactVersion(
      version: 1,
      content: {'markdown': '# 标题'},
      note: '初稿',
      createdAt: 1,
    );
    const artifact = Artifact(
      id: 'a-1',
      title: '文档',
      kind: ArtifactKind.document,
      currentVersion: 1,
      versions: [version],
      createdAt: 1,
      updatedAt: 1,
      publishedVersion: null,
      publishedAt: null,
    );
    const comment = ArtifactComment(
      id: 'c-1',
      artifactId: 'a-1',
      version: 1,
      anchor: 'overall',
      text: '补充',
      resolved: false,
      createdAt: 1,
    );
    connection.handlers[HostMethods.artifactsList] = (_) => [artifact.toJson()];
    connection.handlers[HostMethods.artifactsCreate] = (_) => artifact.toJson();
    connection.handlers[HostMethods.artifactsUpdate] = (_) => artifact
        .copyWith(
          currentVersion: 2,
          versions: [
            version,
            const ArtifactVersion(
              version: 2,
              content: {'markdown': '# 新标题'},
              note: null,
              createdAt: 2,
            ),
          ],
        )
        .toJson();
    connection.handlers[HostMethods.artifactsRevert] = (_) => artifact.toJson();
    connection.handlers[HostMethods.artifactsDelete] = (_) => null;
    connection.handlers[HostMethods.artifactsCommentsList] = (_) => [
      comment.toJson(),
    ];
    connection.handlers[HostMethods.artifactsCommentsAdd] = (_) =>
        comment.toJson();
    connection.handlers[HostMethods.artifactsCommentsResolve] = (_) =>
        comment.copyWith(resolved: true).toJson();
    connection.handlers[HostMethods.artifactsExport] = (_) =>
        const ArtifactExportResult(
          format: 'html',
          fileName: '文档-v1.html',
          path: '/tmp/文档-v1.html',
          sizeBytes: 100,
        ).toJson();
    connection.handlers[HostMethods.artifactsPublish] = (_) =>
        const ArtifactPublishResult(
          url: 'http://127.0.0.1:4567/p/a-1',
          version: 1,
          publishedAt: 2,
        ).toJson();
    connection.handlers[HostMethods.artifactsUnpublish] = (_) => null;

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    expect((await controller.listArtifacts()).single.id, 'a-1');
    final created = await controller.createArtifact(
      const ArtifactCreateParams(
        title: '文档',
        kind: ArtifactKind.document,
        content: {'markdown': '# 标题'},
      ),
    );
    expect(created.title, '文档');
    final updated = await controller.updateArtifact(
      const ArtifactUpdateParams(id: 'a-1', content: {'markdown': '# 新标题'}),
    );
    expect(updated.currentVersion, 2);
    final reverted = await controller.revertArtifact(
      const ArtifactRevertParams(id: 'a-1', version: 1),
    );
    expect(reverted.id, 'a-1');
    final comments = await controller.listArtifactComments('a-1');
    expect(comments.single.anchor, 'overall');
    final added = await controller.addArtifactComment(
      const ArtifactCommentAddParams(
        artifactId: 'a-1',
        anchor: 'overall',
        text: '补充',
      ),
    );
    expect(added.id, 'c-1');
    final resolved = await controller.resolveArtifactComment(
      const ArtifactCommentResolveParams(artifactId: 'a-1', commentId: 'c-1'),
    );
    expect(resolved.resolved, isTrue);
    final exported = await controller.exportArtifact(
      const ArtifactExportParams(id: 'a-1', format: 'html'),
    );
    expect(exported.path, '/tmp/文档-v1.html');
    final published = await controller.publishArtifact(
      const ArtifactPublishParams(id: 'a-1'),
    );
    expect(published.url, 'http://127.0.0.1:4567/p/a-1');
    await controller.unpublishArtifact('a-1');
    await controller.deleteArtifact('a-1');
    expect(
      connection.requests.where(
        (request) => request.$1 == HostMethods.artifactsDelete,
      ),
      hasLength(1),
    );
  });

  test('manages plugins, skills, mcp, bots and marketplace', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    const plugin = PluginInfo(
      manifest: PluginManifest(
        id: 'chinese-helper',
        name: '中文助手',
        version: '1.0.0',
        instructions: '用中文',
      ),
      enabled: true,
      source: 'catalog',
      installedAt: 1,
    );
    const skill = SkillInfo(
      id: 's-1',
      name: 'Skill',
      description: '',
      instructions: 'rule',
      enabled: true,
      builtin: false,
      createdAt: 1,
      updatedAt: 1,
    );
    const server = McpServerInfo(
      id: 'm-1',
      name: 'fs',
      command: 'npx',
      args: ['a'],
      env: {},
      enabled: true,
      createdAt: 1,
      updatedAt: 1,
    );
    const bot = BotInfo(
      id: 'b-1',
      name: '审阅者',
      role: '审查',
      enabled: true,
      createdAt: 1,
      updatedAt: 1,
    );
    const marketItem = MarketplaceItem(
      id: 'chinese-helper',
      kind: MarketplaceItemKind.plugin,
      name: '中文助手',
      description: '',
      version: '1.0.0',
    );
    connection.handlers[HostMethods.pluginsList] = (_) => [plugin.toJson()];
    connection.handlers[HostMethods.pluginsInstall] = (_) => plugin.toJson();
    connection.handlers[HostMethods.pluginsSetEnabled] = (_) =>
        plugin.copyWith(enabled: false).toJson();
    connection.handlers[HostMethods.pluginsUninstall] = (_) => null;
    connection.handlers[HostMethods.skillsList] = (_) => [skill.toJson()];
    connection.handlers[HostMethods.skillsCreate] = (_) => skill.toJson();
    connection.handlers[HostMethods.skillsUpdate] = (_) => skill.toJson();
    connection.handlers[HostMethods.skillsDelete] = (_) => null;
    connection.handlers[HostMethods.mcpList] = (_) => [server.toJson()];
    connection.handlers[HostMethods.mcpCreate] = (_) => server.toJson();
    connection.handlers[HostMethods.mcpUpdate] = (_) => server.toJson();
    connection.handlers[HostMethods.mcpDelete] = (_) => null;
    connection.handlers[HostMethods.botsList] = (_) => [bot.toJson()];
    connection.handlers[HostMethods.botsCreate] = (_) => bot.toJson();
    connection.handlers[HostMethods.botsUpdate] = (_) => bot.toJson();
    connection.handlers[HostMethods.botsDelete] = (_) => null;
    connection.handlers[HostMethods.marketplaceList] = (_) => [
      marketItem.toJson(),
    ];
    connection.handlers[HostMethods.marketplaceInstall] = (_) =>
        const MarketplaceInstallResult(
          id: 'chinese-helper',
          kind: MarketplaceItemKind.plugin,
          name: '中文助手',
        ).toJson();

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    expect((await controller.listPlugins()).single.id, 'chinese-helper');
    expect((await controller.installPlugin('/tmp/p')).name, '中文助手');
    expect(
      (await controller.setPluginEnabled('chinese-helper', false)).enabled,
      isFalse,
    );
    await controller.uninstallPlugin('chinese-helper');
    expect((await controller.listSkills()).single.name, 'Skill');
    expect(
      (await controller.createSkill(
        const SkillCreateParams(name: 'Skill', instructions: 'rule'),
      )).id,
      's-1',
    );
    expect(
      (await controller.updateSkill(
        const SkillUpdateParams(id: 's-1', enabled: false),
      )).id,
      's-1',
    );
    await controller.deleteSkill('s-1');
    expect((await controller.listMcpServers()).single.name, 'fs');
    expect(
      (await controller.createMcpServer(
        const McpServerCreateParams(name: 'fs', command: 'npx'),
      )).id,
      'm-1',
    );
    await controller.updateMcpServer(
      const McpServerUpdateParams(id: 'm-1', enabled: false),
    );
    await controller.deleteMcpServer('m-1');
    expect((await controller.listBots()).single.name, '审阅者');
    expect(
      (await controller.createBot(const BotCreateParams(name: '审阅者'))).id,
      'b-1',
    );
    await controller.updateBot(const BotUpdateParams(id: 'b-1', role: '新'));
    await controller.deleteBot('b-1');
    expect((await controller.listMarketplace()).single.id, 'chinese-helper');
    expect(
      (await controller.installMarketplaceItem('chinese-helper')).name,
      '中文助手',
    );
  });

  test('drives built-in browser, devices and computer tools', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    const page = BrowserPage(
      url: 'http://example.test/',
      title: '首页',
      text: 'hello',
      links: [BrowserLink(text: '下一页', url: 'http://example.test/next')],
      canGoBack: false,
    );
    connection.handlers[HostMethods.toolsList] = (_) => [
      const BuiltinToolInfo(
        id: 'browser',
        name: '内置浏览器',
        description: '浏览器',
        available: true,
      ).toJson(),
    ];
    connection.handlers[HostMethods.browserNavigate] = (_) => page.toJson();
    connection.handlers[HostMethods.browserClick] = (_) => page.toJson();
    connection.handlers[HostMethods.browserBack] = (_) => page.toJson();
    connection.handlers[HostMethods.browserSnapshot] = (_) => page.toJson();
    connection.handlers[HostMethods.devicesList] = (_) => [
      const DeviceInfo(
        id: 'dev-1',
        name: 'iPhone',
        platform: 'ios',
        state: 'Booted',
      ).toJson(),
    ];
    connection.handlers[HostMethods.computerScreenshot] = (_) =>
        const ComputerScreenshotResult(path: '/tmp/shot.png').toJson();

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    expect((await controller.listTools()).single.id, 'browser');
    expect(
      (await controller.browserNavigate('http://example.test/')).title,
      '首页',
    );
    expect((await controller.browserClick('0')).title, '首页');
    expect((await controller.browserBack()).title, '首页');
    expect((await controller.browserSnapshot()).url, 'http://example.test/');
    expect((await controller.listDevices()).single.name, 'iPhone');
    expect((await controller.computerScreenshot()).path, '/tmp/shot.png');
  });

  test('manages remote pairing status', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    const offer = RemotePairingOffer(
      id: 'pair-1',
      code: '123456',
      url: 'http://192.168.1.5:4580/?pair=pair-1#key=abc',
      expiresAt: 5000,
    );
    connection.handlers[HostMethods.remoteStatus] = (_) => const RemoteStatus(
      running: true,
      url: 'http://192.168.1.5:4580',
      pairedConnections: 1,
      pairing: offer,
    ).toJson();
    connection.handlers[HostMethods.remoteCreatePairing] = (_) =>
        offer.toJson();
    connection.handlers[HostMethods.remoteCancelPairing] = (_) => null;
    connection.handlers[HostMethods.remoteConfigure] = (params) {
      expect((params! as Map)['relayUrl'], 'http://relay.example:4570');
      expect((params as Map)['relayToken'], 'secret');
      return const RemoteStatus(
        running: true,
        url: 'http://relay.example:4570/client',
        pairedConnections: 0,
        pairing: null,
        relayUrl: 'http://relay.example:4570/client',
      ).toJson();
    };

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    final status = await controller.remoteStatus();
    expect(status.running, isTrue);
    expect(status.pairedConnections, 1);
    expect(status.pairing?.code, '123456');
    final created = await controller.createRemotePairing();
    expect(created.id, 'pair-1');
    final configured = await controller.configureRemote(
      relayUrl: 'http://relay.example:4570',
      relayToken: 'secret',
    );
    expect(configured.relayUrl, 'http://relay.example:4570/client');
    await controller.cancelRemotePairing();
    expect(
      connection.requests.where(
        (request) => request.$1 == HostMethods.remoteCancelPairing,
      ),
      hasLength(1),
    );
  });

  test('manages SSH remote targets and tunnels', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    const target = SshTargetInfo(
      id: 'ssh-1',
      name: '开发机',
      host: 'dev.example.com',
      user: 'cals',
      sshPort: 2222,
      localPort: 4600,
      remotePort: 4567,
      tunnelRunning: false,
      createdAt: 1,
    );
    connection.handlers[HostMethods.sshTargetsList] = (_) => [target.toJson()];
    connection.handlers[HostMethods.sshTargetsCreate] = (_) => target.toJson();
    connection.handlers[HostMethods.sshTargetsDelete] = (_) => null;
    connection.handlers[HostMethods.sshTargetsTest] = (_) =>
        const SshTestResult(ok: true, output: 'athena-ok').toJson();
    connection.handlers[HostMethods.sshTunnelOpen] = (_) =>
        const SshTunnelResult(
          running: true,
          localPort: 4600,
          remotePort: 4567,
        ).toJson();
    connection.handlers[HostMethods.sshTunnelClose] = (_) =>
        const SshTunnelResult(
          running: false,
          localPort: 4600,
          remotePort: 4567,
        ).toJson();
    connection.handlers[HostMethods.sshDeploy] = (_) => const SshDeployResult(
      ok: true,
      output: 'athena-deployed',
      token: 'deadbeef',
    ).toJson();

    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();

    expect((await controller.listSshTargets()).single.name, '开发机');
    final created = await controller.createSshTarget(
      const SshTargetCreateParams(name: '开发机', host: 'dev.example.com'),
    );
    expect(created.id, 'ssh-1');
    expect((await controller.testSshTarget('ssh-1')).ok, isTrue);
    expect((await controller.openSshTunnel('ssh-1')).running, isTrue);
    expect((await controller.closeSshTunnel('ssh-1')).running, isFalse);
    final deployed = await controller.deploySshTarget('ssh-1');
    expect(deployed.ok, isTrue);
    expect(deployed.token, 'deadbeef');
    await controller.deleteSshTarget('ssh-1');
    expect(
      connection.requests.where(
        (request) => request.$1 == HostMethods.sshTargetsDelete,
      ),
      hasLength(1),
    );
  });

  test('saves a problem report', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    connection.handlers[HostMethods.reportsCreate] = (params) {
      final map = params! as Map;
      expect(map['title'], '崩溃');
      expect(map['details'], '复现步骤');
      expect((map['context']! as Map)['platform'], 'test');
      return const ProblemReportResult(
        id: 'r-1',
        path: '/tmp/reports/r-1.md',
        createdAt: 1,
      ).toJson();
    };
    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    final result = await controller.createProblemReport(
      const ProblemReportCreateParams(
        title: '崩溃',
        details: '复现步骤',
        context: {'platform': 'test'},
      ),
    );
    expect(result.path, '/tmp/reports/r-1.md');
  });

  test('checks for updates', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    connection.handlers[HostMethods.updateCheck] = (_) => const UpdateStatus(
      currentVersion: '0.1.0',
      latestVersion: '0.2.0',
      available: true,
      notes: '修复若干问题',
      url: 'https://example.com/release',
      error: null,
    ).toJson();
    connection.handlers[HostMethods.updateDownload] = (params) {
      expect((params! as Map)['url'], 'https://example.com/release');
      return const UpdateDownloadResult(
        path: '/tmp/updates/athena.zip',
        sizeBytes: 123,
      ).toJson();
    };
    connection.handlers[HostMethods.updateApply] = (params) {
      expect((params! as Map)['path'], '/tmp/updates/athena.zip');
      return const UpdateApplyResult(launched: true, output: 'opened').toJson();
    };
    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    final status = await controller.checkForUpdates();
    expect(status.available, isTrue);
    expect(status.latestVersion, '0.2.0');
    expect(status.notes, '修复若干问题');
    final downloaded = await controller.downloadUpdate(
      'https://example.com/release',
    );
    expect(downloaded.path, '/tmp/updates/athena.zip');
    expect(downloaded.sizeBytes, 123);
    final applied = await controller.applyUpdate(downloaded.path);
    expect(applied.launched, isTrue);
  });

  test('caps panes at nine', () async {
    connection.handlers[HostMethods.sessionsList] = (_) => <Object?>[];
    final controller = createController();
    addTearDown(controller.dispose);
    await controller.start();
    for (var i = 0; i < 12; i++) {
      await controller.addPane();
    }
    expect(controller.panes, hasLength(WorkbenchController.maxPanes));
  });
}
