import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

void main() {
  test('round-trips extension contract types', () {
    final plugin = PluginInfo.fromJson(
      const PluginInfo(
        manifest: PluginManifest(
          id: 'hello-plugin',
          name: 'Hello',
          version: '1.0.0',
          description: 'demo',
          instructions: 'be nice',
          env: {'A': '1'},
          main: 'main.dart',
        ),
        enabled: true,
        source: 'local',
        installedAt: 10,
      ).toJson(),
    );
    expect(plugin.id, 'hello-plugin');
    expect(plugin.manifest.env['A'], '1');
    expect(plugin.manifest.main, 'main.dart');

    final skill = SkillInfo.fromJson(
      const SkillInfo(
        id: 's-1',
        name: 'Skill',
        description: 'desc',
        instructions: 'rule',
        enabled: true,
        builtin: false,
        createdAt: 1,
        updatedAt: 2,
      ).toJson(),
    );
    expect(skill.instructions, 'rule');

    final server = McpServerInfo.fromJson(
      const McpServerInfo(
        id: 'm-1',
        name: 'fs',
        command: 'npx',
        args: ['-y', 'server'],
        env: {'ROOT': '/tmp'},
        enabled: true,
        createdAt: 1,
        updatedAt: 1,
      ).toJson(),
    );
    expect(server.args, ['-y', 'server']);
    expect(server.env['ROOT'], '/tmp');

    final bot = BotInfo.fromJson(
      const BotInfo(
        id: 'b-1',
        name: '审阅者',
        role: '审查代码',
        enabled: true,
        createdAt: 1,
        updatedAt: 1,
      ).toJson(),
    );
    expect(bot.role, '审查代码');

    final item = MarketplaceItem.fromJson(
      const MarketplaceItem(
        id: 'chinese-helper',
        kind: MarketplaceItemKind.plugin,
        name: '中文助手',
        description: 'desc',
        version: '1.0.0',
        instructions: '用中文',
        env: {'X': '1'},
      ).toJson(),
    );
    expect(item.kind, MarketplaceItemKind.plugin);
    expect(item.env['X'], '1');

    final result = MarketplaceInstallResult.fromJson(
      const MarketplaceInstallResult(
        id: 'chinese-helper',
        kind: MarketplaceItemKind.plugin,
        name: '中文助手',
      ).toJson(),
    );
    expect(result.kind, MarketplaceItemKind.plugin);

    final install = PluginInstallParams.fromJson(
      const PluginInstallParams(path: '/tmp/plugin').toJson(),
    );
    expect(install.path, '/tmp/plugin');
    final toggle = PluginSetEnabledParams.fromJson(
      const PluginSetEnabledParams(id: 'x', enabled: false).toJson(),
    );
    expect(toggle.enabled, isFalse);
  });
}
