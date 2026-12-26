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

class _WorkspaceConnection implements DaemonConnection {
  final _events = StreamController<HostEvent>.broadcast();
  final _closed = StreamController<void>.broadcast();
  final List<(String, Object?)> requests = [];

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
    requests.add((method, params));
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
      case HostMethods.sessionsUnwatch:
        return null;
      case HostMethods.filesList:
        final path = (params! as Map)['path'] as String? ?? '';
        if (path == 'lib') {
          return [
            WorkspaceFile(
              name: 'main.dart',
              path: 'lib/main.dart',
              isDirectory: false,
            ).toJson(),
          ];
        }
        return [
          WorkspaceFile(name: 'lib', path: 'lib', isDirectory: true).toJson(),
          WorkspaceFile(
            name: 'readme.md',
            path: 'readme.md',
            isDirectory: false,
          ).toJson(),
        ];
      case HostMethods.filesRead:
        return const FileReadResult(
          path: 'readme.md',
          text: 'hello\n',
        ).toJson();
      case HostMethods.filesWrite:
        return null;
      case HostMethods.filesSearch:
        return [
          FileSearchMatch(
            path: 'lib/main.dart',
            line: 1,
            text: 'void main() {}',
          ).toJson(),
        ];
      case HostMethods.gitStatus:
        return const GitStatusResult(
          isRepo: true,
          branch: 'main',
          changes: [GitChange(path: 'readme.md', status: ' M')],
          commits: [
            GitCommit(
              hash: 'abc1234',
              author: 'Cals',
              subject: 'initial',
              at: 0,
            ),
          ],
        ).toJson();
      case HostMethods.gitDiff:
        return const GitDiffResult(diff: '+hello').toJson();
      case HostMethods.gitPr:
        return null;
      case HostMethods.terminalRun:
        return const TerminalRunResult(exitCode: 0, output: 'hello\n').toJson();
      case HostMethods.sessionsSideQuestion:
        return const SideQuestionResult(answer: '因为散射').toJson();
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('unified right panel exposes files, search, git, terminal, ask', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final connection = _WorkspaceConnection();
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
    expect(find.text('Diff 审查'), findsOneWidget);

    // 文件树与编辑器。
    await tester.tap(find.byKey(const ValueKey('panel-tab-files')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('file-dir-lib')), findsOneWidget);
    expect(find.text('lib'), findsOneWidget);
    expect(find.text('readme.md'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('file-dir-lib')));
    await tester.pumpAndSettle();
    expect(find.text('main.dart'), findsOneWidget);

    await tester.tap(find.text('readme.md'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('files-editor')), findsOneWidget);
    expect(find.text('hello\n'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('files-editor')),
      'changed\n',
    );
    await tester.pump();
    await tester.tap(find.text('保存*'));
    await tester.pumpAndSettle();
    expect(find.text('已保存'), findsOneWidget);
    final write = connection.requests.lastWhere(
      (request) => request.$1 == HostMethods.filesWrite,
    );
    final writeParams = write.$2! as Map;
    expect(writeParams['path'], 'readme.md');
    expect(writeParams['text'], 'changed\n');

    // 搜索。
    await tester.tap(find.byKey(const ValueKey('panel-tab-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('search-query')), 'main');
    await tester.tap(find.byKey(const ValueKey('search-submit')));
    await tester.pumpAndSettle();
    expect(find.text('lib/main.dart:1'), findsOneWidget);
    expect(find.text('void main() {}'), findsOneWidget);

    // Git 状态与 diff。
    await tester.tap(find.byKey(const ValueKey('panel-tab-git')));
    await tester.pumpAndSettle();
    expect(find.text('分支：main'), findsOneWidget);
    expect(find.text('改动 (1)'), findsOneWidget);
    expect(find.text('没有关联的 PR'), findsOneWidget);
    expect(find.text('initial'), findsOneWidget);
    await tester.tap(find.text('readme.md'));
    await tester.pumpAndSettle();
    expect(find.text('+hello'), findsOneWidget);

    // 每会话终端。
    await tester.tap(find.byKey(const ValueKey('panel-tab-terminal')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('terminal-command')),
      'echo hello',
    );
    await tester.tap(find.byKey(const ValueKey('terminal-run')));
    await tester.pumpAndSettle();
    expect(find.textContaining('hello'), findsWidgets);
    expect(find.textContaining('退出码 0'), findsOneWidget);

    // 旁路问答。
    await tester.tap(find.byKey(const ValueKey('panel-tab-ask')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('ask-question')), '为什么');
    await tester.tap(find.byKey(const ValueKey('ask-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('因为散射'), findsOneWidget);
  });
}
