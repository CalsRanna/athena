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

const _home = BrowserPage(
  url: 'http://example.test/',
  title: '首页',
  text: '欢迎来到首页',
  links: [BrowserLink(text: '下一页', url: 'http://example.test/next')],
  canGoBack: false,
);

const _next = BrowserPage(
  url: 'http://example.test/next',
  title: '第二页',
  text: '你点击了下一页',
  links: [],
  canGoBack: true,
);

class _ToolsConnection implements DaemonConnection {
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
      case HostMethods.toolsList:
        return [
          const BuiltinToolInfo(
            id: 'browser',
            name: '内置浏览器',
            description: '浏览页面',
            available: true,
          ).toJson(),
          const BuiltinToolInfo(
            id: 'computer',
            name: 'Computer use',
            description: '截屏',
            available: true,
          ).toJson(),
        ];
      case HostMethods.browserNavigate:
        final url = (params! as Map)['url'] as String;
        return (url.endsWith('/next') ? _next : _home).toJson();
      case HostMethods.browserClick:
        final target = (params! as Map)['target'] as String;
        return (target.contains('next') || target.contains('下一页')
                ? _next
                : _home)
            .toJson();
      case HostMethods.browserBack:
        return _home.toJson();
      case HostMethods.devicesList:
        return [
          const DeviceInfo(
            id: 'dev-1',
            name: 'iPhone 16',
            platform: 'ios',
            state: 'Booted',
          ).toJson(),
        ];
      case HostMethods.computerScreenshot:
        return const ComputerScreenshotResult(path: '/tmp/shot.png').toJson();
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('tools tab drives browser click flow, devices and screenshot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = WorkbenchController(
      connection: _ToolsConnection(),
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
    await tester.ensureVisible(find.byKey(const ValueKey('panel-tab-tools')));
    await tester.tap(find.byKey(const ValueKey('panel-tab-tools')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('browser-url')),
      'http://example.test/',
    );
    await tester.tap(find.byKey(const ValueKey('browser-go')));
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
    expect(find.text('欢迎来到首页'), findsOneWidget);
    expect(find.byKey(const ValueKey('browser-link-0')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('browser-link-0')));
    await tester.pumpAndSettle();
    expect(find.text('第二页'), findsOneWidget);
    expect(find.text('你点击了下一页'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('browser-back')));
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);

    expect(find.text('iPhone 16 · ios · Booted'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('computer-screenshot')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('tools-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.byKey(const ValueKey('computer-screenshot')));
    await tester.pumpAndSettle();
    expect(find.textContaining('/tmp/shot.png'), findsOneWidget);
  });
}
