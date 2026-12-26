import 'dart:async';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/main.dart';
import 'package:athena_desktop/src/daemon_client.dart';
import 'package:athena_desktop/src/workbench_controller.dart';
import 'package:athena_desktop/ui/athena_workbench_page.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyConnection implements DaemonConnection {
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
    if (method == HostMethods.agentsList) {
      return [
        const AgentInfo(
          id: 'fake',
          name: 'Fake Agent',
          available: true,
        ).toJson(),
      ];
    }
    if (method == HostMethods.sessionsList) return <Object?>[];
    throw StateError('Unhandled method: $method');
  }

  @override
  Future<void> close() async {}
}

const _endpoint = DaemonEndpoint(
  host: '127.0.0.1',
  port: 4567,
  token: 'token',
  pid: 1,
);

void main() {
  testWidgets('workbench shows the empty state after connecting', (
    tester,
  ) async {
    final controller = WorkbenchController(
      connection: _EmptyConnection(),
      locateDaemon: () async => _endpoint,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('项目'), findsOneWidget);
    expect(find.text('还没有会话'), findsWidgets);
    expect(find.text('发送'), findsOneWidget);
    expect(find.text('新建会话'), findsOneWidget);
    expect(find.text('会话会显示在这里。'), findsOneWidget);
    expect(find.byTooltip('选择文件夹'), findsOneWidget);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.text('Fake Agent'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('Fake Agent'), findsNothing);
  });

  testWidgets('workbench shows connection errors with retry', (tester) async {
    final controller = WorkbenchController(
      connection: _EmptyConnection(),
      locateDaemon: () async => throw StateError('daemon offline'),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('无法连接 daemon'), findsOneWidget);
    expect(find.textContaining('daemon offline'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
  });
}
