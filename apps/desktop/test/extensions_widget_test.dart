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

class _ExtensionsConnection implements DaemonConnection {
  final _events = StreamController<HostEvent>.broadcast();
  final _closed = StreamController<void>.broadcast();
  final List<PluginInfo> plugins = [];
  final List<SkillInfo> skills = [
    const SkillInfo(
      id: 'builtin-concise',
      name: '简洁回答',
      description: '回答保持简洁。',
      instructions: '回答保持简洁。',
      enabled: false,
      builtin: true,
      createdAt: 0,
      updatedAt: 0,
    ),
  ];
  final List<McpServerInfo> mcpServers = [];
  final List<BotInfo> bots = [];
  final List<MarketplaceItem> marketplace = const [
    MarketplaceItem(
      id: 'chinese-helper',
      kind: MarketplaceItemKind.plugin,
      name: '中文助手',
      description: '让所有 Agent 始终用简洁中文回答。',
      version: '1.0.0',
      instructions: '请始终使用中文回答，并保持简洁。',
    ),
    MarketplaceItem(
      id: 'commit-message',
      kind: MarketplaceItemKind.skill,
      name: '提交信息规范',
      description: '按 Conventional Commits 写提交信息。',
      version: '1.0.0',
      instructions: '使用 Conventional Commits。',
    ),
  ];
  int _skillSequence = 0;
  int _mcpSequence = 0;
  int _botSequence = 0;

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
    final map = params is Map
        ? params.cast<String, Object?>()
        : const <String, Object?>{};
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
      case HostMethods.pluginsList:
        return [for (final plugin in plugins) plugin.toJson()];
      case HostMethods.pluginsInstall:
        return plugins.first.toJson();
      case HostMethods.pluginsSetEnabled:
        final id = map['id'] as String;
        final index = plugins.indexWhere((item) => item.id == id);
        final updated = plugins[index].copyWith(
          enabled: map['enabled'] as bool,
        );
        plugins[index] = updated;
        return updated.toJson();
      case HostMethods.pluginsUninstall:
        plugins.removeWhere((item) => item.id == map['id']);
        return null;
      case HostMethods.skillsList:
        return [for (final skill in skills) skill.toJson()];
      case HostMethods.skillsCreate:
        final now = 1000 + _skillSequence;
        final skill = SkillInfo(
          id: 's-${++_skillSequence}',
          name: map['name'] as String,
          description: map['description'] as String? ?? '',
          instructions: map['instructions'] as String,
          enabled: map['enabled'] != false,
          builtin: false,
          createdAt: now,
          updatedAt: now,
        );
        skills.add(skill);
        return skill.toJson();
      case HostMethods.skillsUpdate:
        final id = map['id'] as String;
        final index = skills.indexWhere((item) => item.id == id);
        final existing = skills[index];
        final updated = existing.copyWith(
          name: map['name'] as String?,
          description: map['description'] as String?,
          instructions: map['instructions'] as String?,
          enabled: map['enabled'] as bool?,
          updatedAt: 2000,
        );
        skills[index] = updated;
        return updated.toJson();
      case HostMethods.skillsDelete:
        skills.removeWhere((item) => item.id == map['id']);
        return null;
      case HostMethods.mcpList:
        return [for (final server in mcpServers) server.toJson()];
      case HostMethods.mcpCreate:
        final now = 1000 + _mcpSequence;
        final server = McpServerInfo(
          id: 'm-${++_mcpSequence}',
          name: map['name'] as String,
          command: map['command'] as String,
          args: [
            for (final item in (map['args'] as List?) ?? const []) '$item',
          ],
          env: const {},
          enabled: map['enabled'] != false,
          createdAt: now,
          updatedAt: now,
        );
        mcpServers.add(server);
        return server.toJson();
      case HostMethods.mcpUpdate:
        final id = map['id'] as String;
        final index = mcpServers.indexWhere((item) => item.id == id);
        final updated = mcpServers[index].copyWith(
          enabled: map['enabled'] as bool?,
          updatedAt: 2000,
        );
        mcpServers[index] = updated;
        return updated.toJson();
      case HostMethods.mcpDelete:
        mcpServers.removeWhere((item) => item.id == map['id']);
        return null;
      case HostMethods.botsList:
        return [for (final bot in bots) bot.toJson()];
      case HostMethods.botsCreate:
        final now = 1000 + _botSequence;
        final bot = BotInfo(
          id: 'b-${++_botSequence}',
          name: map['name'] as String,
          role: map['role'] as String? ?? '',
          enabled: map['enabled'] != false,
          createdAt: now,
          updatedAt: now,
        );
        bots.add(bot);
        return bot.toJson();
      case HostMethods.botsUpdate:
        final id = map['id'] as String;
        final index = bots.indexWhere((item) => item.id == id);
        final updated = bots[index].copyWith(enabled: map['enabled'] as bool?);
        bots[index] = updated;
        return updated.toJson();
      case HostMethods.botsDelete:
        bots.removeWhere((item) => item.id == map['id']);
        return null;
      case HostMethods.marketplaceList:
        return [for (final item in marketplace) item.toJson()];
      case HostMethods.marketplaceInstall:
        final id = map['id'] as String;
        final item = marketplace.firstWhere((entry) => entry.id == id);
        if (item.kind == MarketplaceItemKind.plugin) {
          plugins.add(
            PluginInfo(
              manifest: PluginManifest(
                id: item.id,
                name: item.name,
                version: item.version,
                description: item.description,
                instructions: item.instructions,
                env: item.env,
              ),
              enabled: true,
              source: 'catalog',
              installedAt: 1000,
            ),
          );
        } else {
          skills.add(
            SkillInfo(
              id: 'skill-${item.id}',
              name: item.name,
              description: item.description,
              instructions: item.instructions,
              enabled: true,
              builtin: false,
              createdAt: 1000,
              updatedAt: 1000,
            ),
          );
        }
        return MarketplaceInstallResult(
          id: item.id,
          kind: item.kind,
          name: item.name,
        ).toJson();
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

Future<void> _scrollTo(WidgetTester tester, String tab, String key) async {
  final finder = find.byKey(ValueKey(key));
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder);
    return;
  }
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byKey(ValueKey('ext-scroll-$tab')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
}

void main() {
  testWidgets('extensions panel installs plugin and manages skills/mcp/bots', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final connection = _ExtensionsConnection();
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
    await tester.ensureVisible(
      find.byKey(const ValueKey('panel-tab-extensions')),
    );
    await tester.tap(find.byKey(const ValueKey('panel-tab-extensions')));
    await tester.pumpAndSettle();
    expect(find.text('还没有安装插件'), findsOneWidget);

    // 从 Market 安装插件并启用。
    await tester.tap(find.byKey(const ValueKey('ext-tab-marketplace')));
    await tester.pumpAndSettle();
    expect(find.text('中文助手'), findsOneWidget);
    await _scrollTo(tester, 'marketplace', 'ext-market-install-chinese-helper');
    await tester.tap(
      find.byKey(const ValueKey('ext-market-install-chinese-helper')),
    );
    await tester.pumpAndSettle();
    expect(find.text('已安装：中文助手'), findsOneWidget);
    expect(connection.plugins.single.id, 'chinese-helper');

    await _scrollTo(tester, 'marketplace', 'ext-market-install-commit-message');
    await tester.tap(
      find.byKey(const ValueKey('ext-market-install-commit-message')),
    );
    await tester.pumpAndSettle();
    expect(
      connection.skills.any((skill) => skill.id == 'skill-commit-message'),
      isTrue,
    );

    await tester.tap(find.byKey(const ValueKey('ext-tab-plugins')));
    await tester.pumpAndSettle();
    expect(find.text('中文助手'), findsWidgets);
    expect(find.textContaining('注入说明：请始终使用中文回答'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('ext-plugin-toggle-chinese-helper')),
    );
    await tester.pumpAndSettle();
    expect(find.text('已停用'), findsOneWidget);
    expect(connection.plugins.single.enabled, isFalse);
    await tester.tap(
      find.byKey(const ValueKey('ext-plugin-toggle-chinese-helper')),
    );
    await tester.pumpAndSettle();
    expect(connection.plugins.single.enabled, isTrue);

    // Skills 新建、启停与删除。
    await tester.tap(find.byKey(const ValueKey('ext-tab-skills')));
    await tester.pumpAndSettle();
    expect(find.text('简洁回答（内置）'), findsOneWidget);
    await _scrollTo(tester, 'skills', 'ext-skill-name');
    await tester.enterText(
      find.byKey(const ValueKey('ext-skill-name')),
      '我的Skill',
    );
    await _scrollTo(tester, 'skills', 'ext-skill-instructions');
    await tester.enterText(
      find.byKey(const ValueKey('ext-skill-instructions')),
      '规则A',
    );
    await _scrollTo(tester, 'skills', 'ext-skill-create');
    await tester.tap(find.byKey(const ValueKey('ext-skill-create')));
    await tester.pumpAndSettle();
    expect(find.text('我的Skill'), findsOneWidget);
    expect(connection.skills.any((item) => item.name == '我的Skill'), isTrue);
    await tester.tap(find.byKey(const ValueKey('ext-tab-mcp')));
    await tester.pumpAndSettle();
    expect(find.text('还没有 MCP 服务器'), findsOneWidget);
    await _scrollTo(tester, 'mcp', 'ext-mcp-name');
    await tester.enterText(find.byKey(const ValueKey('ext-mcp-name')), 'fs');
    await _scrollTo(tester, 'mcp', 'ext-mcp-command');
    await tester.enterText(
      find.byKey(const ValueKey('ext-mcp-command')),
      'npx',
    );
    await _scrollTo(tester, 'mcp', 'ext-mcp-args');
    await tester.enterText(find.byKey(const ValueKey('ext-mcp-args')), 'a b');
    await _scrollTo(tester, 'mcp', 'ext-mcp-create');
    await tester.tap(find.byKey(const ValueKey('ext-mcp-create')));
    await tester.pumpAndSettle();
    await _scrollTo(tester, 'mcp', 'ext-mcp-toggle-m-1');
    expect(find.text('npx a b'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ext-mcp-toggle-m-1')));
    await tester.pumpAndSettle();
    expect(connection.mcpServers.single.enabled, isFalse);
    await tester.tap(find.byKey(const ValueKey('ext-mcp-delete-m-1')));
    await tester.pumpAndSettle();
    expect(connection.mcpServers, isEmpty);

    // Bots。
    await tester.tap(find.byKey(const ValueKey('ext-tab-bots')));
    await tester.pumpAndSettle();
    await _scrollTo(tester, 'bots', 'ext-bot-name');
    await tester.enterText(find.byKey(const ValueKey('ext-bot-name')), '审阅者');
    await _scrollTo(tester, 'bots', 'ext-bot-role');
    await tester.enterText(find.byKey(const ValueKey('ext-bot-role')), '审查代码');
    await _scrollTo(tester, 'bots', 'ext-bot-create');
    await tester.tap(find.byKey(const ValueKey('ext-bot-create')));
    await tester.pumpAndSettle();
    expect(connection.bots.single.name, '审阅者');
    await _scrollTo(tester, 'bots', 'ext-bot-delete-b-1');
    await tester.tap(find.byKey(const ValueKey('ext-bot-delete-b-1')));
    await tester.pumpAndSettle();
    expect(connection.bots, isEmpty);
  });
}
