import 'dart:async';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/main.dart';
import 'package:athena_desktop/src/daemon_client.dart';
import 'package:athena_desktop/src/workbench_controller.dart';
import 'package:athena_desktop/ui/athena_workbench_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _endpoint = DaemonEndpoint(
  host: '127.0.0.1',
  port: 4567,
  token: 'token',
  pid: 1,
);

const _summary = SessionSummary(
  id: 's1',
  agentId: 'fake',
  projectPath: '/tmp/project',
  scratch: false,
  title: '面板测试',
  status: SessionStatus.ready,
  attention: SessionAttention.none,
  permissionCount: 0,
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

const _snapshot = SessionSnapshot(
  session: SessionView(
    id: 's1',
    agentId: 'fake',
    projectPath: '/tmp/project',
    acpSessionId: null,
    status: SessionStatus.ready,
    title: '面板测试',
    error: null,
    turnStartedAt: null,
    turnStartUsed: null,
    createdAt: 1,
    updatedAt: 1,
    parentId: null,
    origin: SessionOrigin.user,
    queuePaused: false,
  ),
  entries: [],
  seq: 0,
  epoch: 'epoch-1',
  older: null,
  plan: null,
);

class _RoutinesConnection implements DaemonConnection {
  final _events = StreamController<HostEvent>.broadcast();
  final _closed = StreamController<void>.broadcast();
  final List<Routine> routines = [];
  final List<String> methods = [];

  @override
  Stream<HostEvent> get events => _events.stream;

  @override
  Stream<void> get onClosed => _closed.stream;

  @override
  bool get isConnected => true;

  @override
  Future<void> connect(DaemonEndpoint endpoint) async {}

  @override
  Future<Object?> request(String method, Object? params) async {
    methods.add(method);
    switch (method) {
      case HostMethods.agentsList:
        return [
          const AgentInfo(
            id: 'fake',
            name: 'Fake Agent',
            available: true,
          ).toJson(),
        ];
      case HostMethods.sessionsList:
        return [_summary.toJson()];
      case HostMethods.sessionsOpen:
        return _snapshot.toJson();
      case HostMethods.sessionsWatch:
        return null;
      case HostMethods.routinesList:
        return [for (final routine in routines) routine.toJson()];
      case HostMethods.routinesCreate:
        final parsed = RoutineCreateParams.fromJson(
          (params! as Map).cast<String, Object?>(),
        );
        final routine = Routine(
          id: 'r-1',
          name: parsed.name,
          prompt: parsed.prompt,
          schedule: parsed.schedule,
          agentId: parsed.agentId,
          projectPath: parsed.projectPath,
          enabled: parsed.enabled,
          createdAt: 1000,
          updatedAt: 1000,
          lastRunAt: null,
          nextRunAt: 2000,
          lastError: null,
        );
        routines.add(routine);
        return routine.toJson();
      case HostMethods.routinesUpdate:
        final parsed = RoutineUpdateParams.fromJson(
          (params! as Map).cast<String, Object?>(),
        );
        final index = routines.indexWhere((item) => item.id == parsed.id);
        final updated = routines[index].copyWith(
          name: parsed.name,
          prompt: parsed.prompt,
          schedule: parsed.schedule,
          enabled: parsed.enabled,
          updatedAt: 2000,
          clearNextRunAt: parsed.enabled == false,
        );
        routines[index] = updated;
        return updated.toJson();
      case HostMethods.routinesDelete:
        final id = (params! as Map)['id'] as String;
        routines.removeWhere((item) => item.id == id);
        return null;
      case HostMethods.routinesRun:
        return const SessionSummary(
          id: 's2',
          agentId: 'fake',
          projectPath: '/tmp/project',
          scratch: false,
          title: '每日巡检',
          status: SessionStatus.running,
          attention: SessionAttention.none,
          permissionCount: 0,
          createdAt: 3000,
          updatedAt: 3000,
          parentId: null,
          origin: SessionOrigin.user,
          description: null,
          missing: false,
          branch: null,
          pinnedAt: null,
          archivedAt: null,
          acpSessionId: null,
          model: null,
        ).toJson();
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('routines tab creates, toggles, runs and deletes routines', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final connection = _RoutinesConnection();
    final controller = WorkbenchController(
      connection: connection,
      locateDaemon: () async => _endpoint,
      pickProject: () async => null,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('打开右侧面板'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('panel-tab-routines')));
    await tester.pumpAndSettle();
    expect(find.text('还没有定时任务'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('routine-name')), '每日巡检');
    await tester.enterText(
      find.byKey(const ValueKey('routine-prompt')),
      '检查仓库状态',
    );
    await tester.enterText(find.byKey(const ValueKey('routine-minutes')), '15');
    await tester.tap(find.byKey(const ValueKey('routine-create')));
    await tester.pumpAndSettle();

    expect(find.text('每日巡检'), findsOneWidget);
    expect(find.text('计划：每隔 15 分钟'), findsOneWidget);
    expect(find.text('已启用'), findsOneWidget);
    expect(connection.routines, hasLength(1));
    expect(connection.routines.single.agentId, 'fake');

    await tester.tap(find.byKey(const ValueKey('routine-toggle-r-1')));
    await tester.pumpAndSettle();
    expect(find.text('已停用'), findsOneWidget);
    expect(connection.routines.single.enabled, isFalse);

    await tester.tap(find.byKey(const ValueKey('routine-run-r-1')));
    await tester.pumpAndSettle();
    expect(connection.methods, contains(HostMethods.routinesRun));

    await tester.tap(find.byKey(const ValueKey('routine-delete-r-1')));
    await tester.pumpAndSettle();
    expect(connection.routines, isEmpty);
    expect(find.text('还没有定时任务'), findsOneWidget);
  });
}
