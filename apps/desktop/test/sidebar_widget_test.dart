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

SessionSummary _summary({
  required String id,
  required String title,
  required String projectPath,
  bool scratch = false,
  SessionStatus status = SessionStatus.ready,
}) => SessionSummary(
  id: id,
  agentId: 'fake',
  projectPath: projectPath,
  scratch: scratch,
  title: title,
  status: status,
  attention: SessionAttention.none,
  permissionCount: 0,
  createdAt: 1,
  updatedAt: 1000,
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

final _summaries = [
  _summary(id: 's1', title: 'Kettu 侧边栏', projectPath: '/tmp/athena'),
  _summary(id: 's2', title: 'Kettu UI 复刻', projectPath: '/tmp/athena'),
  _summary(id: 's3', title: '了解项目组织架构', projectPath: '/tmp/foxy'),
];

SessionSnapshot _snapshot(String id) {
  final summary = _summaries.firstWhere((item) => item.id == id);
  return SessionSnapshot(
    session: SessionView(
      id: summary.id,
      agentId: summary.agentId,
      projectPath: summary.projectPath,
      acpSessionId: null,
      status: summary.status,
      title: summary.title,
      error: null,
      turnStartedAt: null,
      turnStartUsed: null,
      createdAt: summary.createdAt,
      updatedAt: summary.updatedAt,
      parentId: summary.parentId,
      origin: summary.origin,
      queuePaused: false,
    ),
    entries: const [],
    seq: 0,
    epoch: 'epoch-1',
    older: null,
    plan: null,
  );
}

class _SidebarConnection implements DaemonConnection {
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
        return [for (final summary in _summaries) summary.toJson()];
      case HostMethods.sessionsOpen:
        return _snapshot((params! as Map)['sessionId'] as String).toJson();
      case HostMethods.sessionsWatch:
      case HostMethods.sessionsUnwatch:
        return null;
      case HostMethods.usageSummary:
        return const UsageSummary(
          sessionCount: 3,
          turnCount: 4,
          toolCount: 5,
          inputTokens: 40000000,
          outputTokens: 30000000,
          cacheReadTokens: 30000000,
          cacheWriteTokens: 0,
          costUsd: null,
          models: [],
        ).toJson();
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('sidebar matches Kettu layout with nav, projects and account', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = WorkbenchController(
      connection: _SidebarConnection(),
      locateDaemon: () async => _endpoint,
      pickProject: () async => '/tmp/other',
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    for (final label in ['新建会话', '总览', '产物', '定时任务', '市场', '用量']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('项目'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('sidebar-projects-header')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    final sidebar = find.byKey(const ValueKey('sidebar'));
    Finder inSidebar(String text) =>
        find.descendant(of: sidebar, matching: find.text(text));
    expect(inSidebar('athena'), findsOneWidget);
    expect(inSidebar('foxy'), findsOneWidget);
    expect(inSidebar('Kettu 侧边栏'), findsOneWidget);
    expect(inSidebar('Kettu UI 复刻'), findsOneWidget);
    expect(inSidebar('了解项目组织架构'), findsOneWidget);
    // 用量徽标：四项 token 合计 1 亿，按中文紧凑写法显示。
    expect(find.text('1.0亿'), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar-account')), findsOneWidget);

    // 项目行可折叠其下的会话。
    await tester.tap(inSidebar('athena'));
    await tester.pumpAndSettle();
    expect(inSidebar('Kettu UI 复刻'), findsNothing);
    expect(inSidebar('了解项目组织架构'), findsOneWidget);

    await tester.tap(inSidebar('athena'));
    await tester.pumpAndSettle();
    expect(inSidebar('Kettu UI 复刻'), findsOneWidget);
  });

  testWidgets('sidebar chooses a folder and opens settings dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = WorkbenchController(
      connection: _SidebarConnection(),
      locateDaemon: () async => _endpoint,
      pickProject: () async => '/tmp/other',
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('选择文件夹'));
    await tester.pumpAndSettle();
    expect(controller.selectedProjectPath, '/tmp/other');

    await tester.tap(find.byKey(const ValueKey('sidebar-settings')));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('新会话 Agent'), findsOneWidget);
    expect(find.text('Fake Agent'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
    expect(find.text('报告问题…'), findsOneWidget);
  });
}
