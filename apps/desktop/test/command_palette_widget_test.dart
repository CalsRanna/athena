import 'dart:async';
import 'dart:io';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/main.dart';
import 'package:athena_desktop/src/l10n.dart';
import 'package:athena_desktop/src/theme_preference.dart';
import 'package:athena_desktop/src/daemon_client.dart';
import 'package:athena_desktop/src/workbench_controller.dart';
import 'package:athena_desktop/ui/athena_workbench_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _endpoint = DaemonEndpoint(
  host: '127.0.0.1',
  port: 4567,
  token: 'token',
  pid: 1,
);

SessionSummary _summary(String id, String title) => SessionSummary(
  id: id,
  agentId: 'fake',
  projectPath: '/tmp/project',
  scratch: false,
  title: title,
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

SessionSnapshot _snapshot(String id, String title) => SessionSnapshot(
  session: SessionView(
    id: id,
    agentId: 'fake',
    projectPath: '/tmp/project',
    acpSessionId: null,
    status: SessionStatus.ready,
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
  entries: const [],
  seq: 0,
  epoch: 'epoch-1',
  older: null,
  plan: null,
);

class _PaletteConnection implements DaemonConnection {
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
        return [_summary('s1', '会话一').toJson(), _summary('s2', '会话二').toJson()];
      case HostMethods.sessionsOpen:
        final id = (params! as Map)['sessionId'] as String;
        return _snapshot(id, id == 's1' ? '会话一' : '会话二').toJson();
      case HostMethods.sessionsWatch:
      case HostMethods.sessionsUnwatch:
        return null;
      case HostMethods.updateCheck:
        return const UpdateStatus(
          currentVersion: '0.1.0',
          latestVersion: '0.2.0',
          available: true,
          notes: '修复若干问题',
          url: 'https://example.com/athena.zip',
          error: null,
        ).toJson();
      case HostMethods.updateDownload:
        return const UpdateDownloadResult(
          path: '/tmp/updates/athena.zip',
          sizeBytes: 42,
        ).toJson();
      case HostMethods.updateApply:
        return const UpdateApplyResult(
          launched: true,
          output: 'opened',
        ).toJson();
      case HostMethods.reportsCreate:
        final map = (params! as Map).cast<String, Object?>();
        expect(map['title'], '崩溃');
        expect(map['details'], '复现步骤');
        return const ProblemReportResult(
          id: 'r-1',
          path: '/tmp/reports/r-1.md',
          createdAt: 1,
        ).toJson();
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('command palette filters actions and opens a session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = WorkbenchController(
      connection: _PaletteConnection(),
      locateDaemon: () async => _endpoint,
      pickProject: () async => null,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();
    expect(find.text('搜索命令或会话…'), findsNothing);

    await tester.tap(find.byTooltip('命令面板 ⌘K'));
    await tester.pumpAndSettle();
    expect(find.text('搜索命令或会话…'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '会话一');
    await tester.pump();
    expect(find.text('打开会话：会话一'), findsOneWidget);
    expect(find.text('打开会话：会话二'), findsNothing);

    await tester.tap(find.text('打开会话：会话一'));
    await tester.pumpAndSettle();
    expect(find.text('搜索命令或会话…'), findsNothing);
    expect(controller.selectedSessionId, 's1');
  });

  testWidgets('command palette navigates with arrow keys and enter', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = WorkbenchController(
      connection: _PaletteConnection(),
      locateDaemon: () async => _endpoint,
      pickProject: () async => null,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('命令面板 ⌘K'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '打开会话');
    await tester.pump();
    expect(find.text('打开会话：会话一'), findsOneWidget);
    expect(find.text('打开会话：会话二'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('搜索命令或会话…'), findsNothing);
    expect(controller.selectedSessionId, 's2');
  });

  testWidgets('control+K opens the palette and escape closes it', (
    tester,
  ) async {
    final controller = WorkbenchController(
      connection: _PaletteConnection(),
      locateDaemon: () async => _endpoint,
      pickProject: () async => null,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('搜索命令或会话…'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('搜索命令或会话…'), findsNothing);
  });

  testWidgets('cycles theme and submits a problem report', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final prefs = ThemePreferenceController(
      storePath:
          '${Directory.systemTemp.path}/athena-test-prefs-'
          '${DateTime.now().microsecondsSinceEpoch}.json',
    );
    addTearDown(prefs.dispose);
    final connection = _PaletteConnection();
    final controller = WorkbenchController(
      connection: connection,
      locateDaemon: () async => _endpoint,
      pickProject: () async => null,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(
        home: AthenaWorkbenchPage(controller: controller),
        themeController: prefs,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('命令面板 ⌘K'));
    await tester.pumpAndSettle();
    expect(find.text('切换主题：跟随系统'), findsOneWidget);
    await tester.tap(find.text('切换主题：跟随系统'));
    await tester.pumpAndSettle();
    expect(prefs.mode, ThemeMode.light);
    expect(prefs.label, '浅色');

    await tester.tap(find.byTooltip('命令面板 ⌘K'));
    await tester.pumpAndSettle();
    expect(find.text('切换主题：浅色'), findsOneWidget);
    await tester.tap(find.text('报告问题…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('report-title')), '崩溃');
    await tester.enterText(
      find.byKey(const ValueKey('report-details')),
      '复现步骤',
    );
    await tester.tap(find.byKey(const ValueKey('report-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('/tmp/reports/r-1.md'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('report-cancel')));
    await tester.pumpAndSettle();
    expect(find.text('报告问题'), findsNothing);

    await tester.tap(find.byTooltip('命令面板 ⌘K'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();
    expect(find.text('发现新版本 0.2.0'), findsOneWidget);
    expect(find.text('修复若干问题'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('update-download')));
    await tester.pumpAndSettle();
    expect(find.textContaining('/tmp/updates/athena.zip'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('update-open')));
    await tester.pumpAndSettle();
    expect(find.textContaining('已打开更新文件'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('update-close')));
    await tester.pumpAndSettle();
    expect(find.text('检查更新'), findsNothing);
  });

  test('theme preference persists to disk', () async {
    final temp = await Directory.systemTemp.createTemp('athena-prefs-');
    addTearDown(() => temp.delete(recursive: true));
    final path = '${temp.path}/desktop_prefs.json';
    final first = ThemePreferenceController(storePath: path);
    addTearDown(first.dispose);
    await first.load();
    await first.setMode(ThemeMode.dark);
    expect(await File(path).readAsString(), contains('"themeMode":"dark"'));
    final reloaded = ThemePreferenceController(storePath: path);
    addTearDown(reloaded.dispose);
    await reloaded.load();
    expect(reloaded.mode, ThemeMode.dark);
  });

  testWidgets('switches language to English and localizes shell', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final locale = LocalePreferenceController(
      storePath:
          '${Directory.systemTemp.path}/athena-test-locale-'
          '${DateTime.now().microsecondsSinceEpoch}.json',
    );
    addTearDown(locale.dispose);
    final controller = WorkbenchController(
      connection: _PaletteConnection(),
      locateDaemon: () async => _endpoint,
      pickProject: () async => null,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AthenaApp(
        home: AthenaWorkbenchPage(controller: controller),
        localeController: locale,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('新建会话'), findsOneWidget);

    await tester.tap(find.byTooltip('命令面板 ⌘K'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('语言：中文'));
    await tester.pumpAndSettle();
    expect(locale.language, AppLanguage.en);
    expect(find.text('New session'), findsOneWidget);
    expect(find.byTooltip('Open side panel'), findsOneWidget);
    expect(find.byTooltip('Command palette ⌘K'), findsOneWidget);

    await tester.tap(find.byTooltip('Open side panel'));
    await tester.pumpAndSettle();
    expect(find.text('Diff review'), findsOneWidget);
    expect(find.text('No file changes in this session yet'), findsOneWidget);
    expect(find.text('Files'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Terminal'), findsOneWidget);
    expect(find.text('Usage'), findsWidgets);
    expect(find.text('Extensions'), findsOneWidget);
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Remote'), findsOneWidget);

    await tester.tap(find.byTooltip('Command palette ⌘K'));
    await tester.pumpAndSettle();
    expect(find.text('Language: English'), findsOneWidget);
  });

  test('language preference persists to disk', () async {
    final temp = await Directory.systemTemp.createTemp('athena-locale-');
    addTearDown(() => temp.delete(recursive: true));
    final path = '${temp.path}/desktop_prefs.json';
    final first = LocalePreferenceController(storePath: path);
    addTearDown(first.dispose);
    await first.load();
    await first.setLanguage(AppLanguage.en);
    expect(await File(path).readAsString(), contains('"language":"en"'));
    final second = LocalePreferenceController(storePath: path);
    addTearDown(second.dispose);
    await second.load();
    expect(second.language, AppLanguage.en);
  });
}
