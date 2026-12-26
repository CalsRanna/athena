import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';
import 'package:athena_plugin_host/athena_plugin_host.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late ExtensionRegistry registry;
  var now = 1767225600000;

  ExtensionRegistry createRegistry() => ExtensionRegistry(
    directory: '${tempDir.path}/extensions',
    now: () => now,
  );

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('athena-ext-');
    now = 1767225600000;
    registry = createRegistry();
    await registry.load();
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('installs a local plugin and exposes its contributions', () async {
    final pluginDir = Directory('${tempDir.path}/my-plugin');
    await pluginDir.create(recursive: true);
    await File('${pluginDir.path}/plugin.json').writeAsString(
      jsonEncode({
        'id': 'hello-plugin',
        'name': 'Hello Plugin',
        'version': '1.0.0',
        'instructions': 'PLUGIN_RULE: always be concise',
        'env': {'ATHENA_PLUGIN_HELLO': '1'},
        'main': 'main.dart',
      }),
    );
    await File('${pluginDir.path}/main.dart').writeAsString('void main() {}');

    final installed = await registry.installPlugin(
      PluginInstallParams(path: pluginDir.path),
    );
    expect(installed.id, 'hello-plugin');
    expect(installed.enabled, isTrue);
    expect(installed.source, 'local');
    expect(
      await File('${tempDir.path}/extensions/plugins/hello-plugin/main.dart')
          .exists(),
      isTrue,
    );
    expect(
      registry.promptInstructions(),
      contains('PLUGIN_RULE: always be concise'),
    );
    expect(registry.agentEnvironment()['ATHENA_PLUGIN_HELLO'], '1');

    final disabled = await registry.setPluginEnabled(
      const PluginSetEnabledParams(id: 'hello-plugin', enabled: false),
    );
    expect(disabled.enabled, isFalse);
    expect(registry.promptInstructions(), isEmpty);
    expect(registry.agentEnvironment(), isEmpty);

    await registry.uninstallPlugin('hello-plugin');
    expect(registry.listPlugins(), isEmpty);
    expect(
      await Directory('${tempDir.path}/extensions/plugins/hello-plugin')
          .exists(),
      isFalse,
    );
  });

  test('rejects invalid plugin manifests', () async {
    final dir = Directory('${tempDir.path}/bad-plugin');
    await dir.create();
    await expectLater(
      registry.installPlugin(PluginInstallParams(path: dir.path)),
      throwsA(isA<ExtensionException>()),
    );
    await File('${dir.path}/plugin.json')
        .writeAsString(jsonEncode({'id': 'Bad ID!', 'name': 'Bad'}));
    await expectLater(
      registry.installPlugin(PluginInstallParams(path: dir.path)),
      throwsA(
        isA<ExtensionException>().having(
          (error) => error.code,
          'code',
          PortErrorCode.invalidParams,
        ),
      ),
    );
  });

  test('manages skills, mcp servers and bots with persistence', () async {
    expect(registry.listSkills().where((skill) => skill.builtin), hasLength(2));

    final skill = await registry.createSkill(
      const SkillCreateParams(
        name: '我的 Skill',
        description: '说明',
        instructions: 'SKILL_RULE',
      ),
    );
    expect(
      registry.promptInstructions().any((text) => text.contains('SKILL_RULE')),
      isTrue,
    );
    final toggled = await registry.updateSkill(
      SkillUpdateParams(id: skill.id, enabled: false),
    );
    expect(toggled.enabled, isFalse);
    expect(
      registry.promptInstructions().any((text) => text.contains('SKILL_RULE')),
      isFalse,
    );
    await expectLater(
      registry.deleteSkill('builtin-concise'),
      throwsA(isA<ExtensionException>()),
    );
    await registry.deleteSkill(skill.id);
    expect(registry.listSkills().where((item) => item.builtin), hasLength(2));

    final server = await registry.createMcpServer(
      const McpServerCreateParams(
        name: 'filesystem',
        command: 'npx',
        args: ['-y', '@modelcontextprotocol/server-filesystem'],
        env: {'ROOT': '/tmp'},
      ),
    );
    expect(server.args, hasLength(2));
    final updatedServer = await registry.updateMcpServer(
      McpServerUpdateParams(id: server.id, enabled: false),
    );
    expect(updatedServer.enabled, isFalse);
    await expectLater(
      registry.createMcpServer(
        const McpServerCreateParams(name: 'empty', command: ''),
      ),
      throwsA(isA<ExtensionException>()),
    );
    await registry.deleteMcpServer(server.id);
    expect(registry.listMcpServers(), isEmpty);

    final bot = await registry.createBot(
      const BotCreateParams(name: '审阅者', role: '负责代码审查'),
    );
    expect(bot.role, '负责代码审查');
    final updatedBot = await registry.updateBot(
      BotUpdateParams(id: bot.id, role: '负责安全审查'),
    );
    expect(updatedBot.role, '负责安全审查');

    final reloaded = createRegistry();
    await reloaded.load();
    expect(reloaded.listBots().single.name, '审阅者');
    expect(reloaded.listSkills().where((item) => item.builtin), hasLength(2));
    await reloaded.deleteBot(bot.id);
    expect(reloaded.listBots(), isEmpty);
  });

  test('installs catalog marketplace items', () async {
    final items = registry.listMarketplace();
    expect(items, hasLength(4));
    expect(
      items.map((item) => item.id),
      containsAll([
        'chinese-helper',
        'code-reviewer',
        'commit-message',
        'test-first',
      ]),
    );

    final pluginResult = await registry.installMarketplaceItem(
      const MarketplaceInstallParams(id: 'chinese-helper'),
    );
    expect(pluginResult.kind, MarketplaceItemKind.plugin);
    final plugin = registry.listPlugins().single;
    expect(plugin.id, 'chinese-helper');
    expect(plugin.enabled, isTrue);
    expect(
      registry.promptInstructions().any((text) => text.contains('中文回答')),
      isTrue,
    );
    expect(
      await File(
        '${tempDir.path}/extensions/plugins/chinese-helper/plugin.json',
      ).exists(),
      isTrue,
    );

    final skillResult = await registry.installMarketplaceItem(
      const MarketplaceInstallParams(id: 'commit-message'),
    );
    expect(skillResult.kind, MarketplaceItemKind.skill);
    expect(
      registry.listSkills().any(
        (skill) => skill.name == '提交信息规范' && skill.enabled,
      ),
      isTrue,
    );

    await expectLater(
      registry.installMarketplaceItem(
        const MarketplaceInstallParams(id: 'missing'),
      ),
      throwsA(isA<ExtensionException>()),
    );
  });
}
