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

class _UsageConnection implements DaemonConnection {
  final _events = StreamController<HostEvent>.broadcast();
  final _closed = StreamController<void>.broadcast();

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
      case HostMethods.usageSummary:
        return const UsageSummary(
          sessionCount: 2,
          turnCount: 3,
          toolCount: 4,
          inputTokens: 120,
          outputTokens: 60,
          cacheReadTokens: 10,
          cacheWriteTokens: 5,
          costUsd: 0.0123,
          models: [
            UsageModelSummary(
              model: 'fake-model',
              inputTokens: 120,
              outputTokens: 60,
              cacheReadTokens: 10,
              cacheWriteTokens: 5,
              costUsd: 0.0123,
            ),
          ],
        ).toJson();
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('usage tab shows token counts, cost and per-model breakdown', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = WorkbenchController(
      connection: _UsageConnection(),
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
    await tester.tap(find.byKey(const ValueKey('panel-tab-usage')));
    await tester.pumpAndSettle();

    expect(find.text('用量与费用'), findsWidgets);
    expect(find.text('会话数'), findsOneWidget);
    expect(find.text('回合数'), findsOneWidget);
    expect(find.text('工具调用'), findsOneWidget);
    expect(find.text('输入 tokens'), findsOneWidget);
    expect(find.text('120'), findsOneWidget);
    expect(find.text('60'), findsOneWidget);
    expect(find.text(r'$0.0123'), findsOneWidget);
    expect(find.text('fake-model'), findsOneWidget);
    expect(find.text('输入 120 · 输出 60'), findsOneWidget);
  });
}
