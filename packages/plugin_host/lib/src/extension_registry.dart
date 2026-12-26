import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

/// 扩展注册表错误，由 daemon 映射为协议错误。
class ExtensionException implements Exception {
  const ExtensionException(this.code, this.message);

  final PortErrorCode code;
  final String message;

  @override
  String toString() => 'ExtensionException(${code.wireName}): $message';
}

/// 扩展注册表：插件、Skills、MCP 服务器、Bots 与 Marketplace 目录。
///
/// 数据持久化在 [directory]/extensions.json；本地安装的插件文件复制到
/// `[directory]/plugins/<id>/`，与宿主其他目录隔离。
class ExtensionRegistry {
  ExtensionRegistry({required this.directory, int Function()? now})
    : _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final String directory;
  final int Function() _now;
  final Map<String, PluginInfo> _plugins = {};
  final Map<String, SkillInfo> _skills = {};
  final Map<String, McpServerInfo> _mcpServers = {};
  final Map<String, BotInfo> _bots = {};
  int _sequence = 0;

  String get _storePath => '$directory${Platform.pathSeparator}extensions.json';
  String get _pluginsDir => '$directory${Platform.pathSeparator}plugins';

  static const List<MarketplaceItem> _catalog = [
    MarketplaceItem(
      id: 'chinese-helper',
      kind: MarketplaceItemKind.plugin,
      name: '中文助手',
      description: '让所有 Agent 始终用简洁中文回答。',
      version: '1.0.0',
      instructions: '请始终使用中文回答，并保持简洁。',
    ),
    MarketplaceItem(
      id: 'code-reviewer',
      kind: MarketplaceItemKind.plugin,
      name: '代码审查员',
      description: '在改动代码后先自查 bug、边界情况与测试。',
      version: '1.0.0',
      instructions: '在修改代码后，先自查潜在 bug、边界情况和测试覆盖，再给出总结。',
      env: {'ATHENA_PLUGIN_CODE_REVIEW': '1'},
    ),
    MarketplaceItem(
      id: 'commit-message',
      kind: MarketplaceItemKind.skill,
      name: '提交信息规范',
      description: '按 Conventional Commits 写提交信息。',
      version: '1.0.0',
      instructions:
          '提交信息使用 Conventional Commits：type(scope): subject，正文说明动机与影响。',
    ),
    MarketplaceItem(
      id: 'test-first',
      kind: MarketplaceItemKind.skill,
      name: '测试先行',
      description: '先补测试并确认失败，再实现功能。',
      version: '1.0.0',
      instructions: '实现或修改功能前先补充对应测试，确认失败后再写实现。',
    ),
  ];

  Future<void> load() async {
    _plugins.clear();
    _skills.clear();
    _mcpServers.clear();
    _bots.clear();
    final file = File(_storePath);
    if (await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        final map = jsonValueMap(decoded, 'extensions.json');
        for (final item in jsonListOrNull(map, 'plugins') ?? const []) {
          final plugin = PluginInfo.fromJson(
            jsonValueMap(item, r'$.plugins[]'),
          );
          _plugins[plugin.id] = plugin;
        }
        for (final item in jsonListOrNull(map, 'skills') ?? const []) {
          final skill = SkillInfo.fromJson(jsonValueMap(item, r'$.skills[]'));
          _skills[skill.id] = skill;
        }
        for (final item in jsonListOrNull(map, 'mcpServers') ?? const []) {
          final server = McpServerInfo.fromJson(
            jsonValueMap(item, r'$.mcpServers[]'),
          );
          _mcpServers[server.id] = server;
        }
        for (final item in jsonListOrNull(map, 'bots') ?? const []) {
          final bot = BotInfo.fromJson(jsonValueMap(item, r'$.bots[]'));
          _bots[bot.id] = bot;
        }
      } on Object {
        // 文件损坏时按空注册表处理。
      }
    }
    _seedBuiltinSkills();
    await _persist();
  }

  void _seedBuiltinSkills() {
    final now = _now();
    final builtins = [
      const SkillInfo(
        id: 'builtin-concise',
        name: '简洁回答',
        description: '回答保持简洁，直接给结论与步骤。',
        instructions: '回答保持简洁，先给结论，再列必要步骤，避免冗长铺垫。',
        enabled: false,
        builtin: true,
        createdAt: 0,
        updatedAt: 0,
      ),
      const SkillInfo(
        id: 'builtin-test',
        name: '先写测试',
        description: '修改逻辑前先确认或补充测试。',
        instructions: '修改业务逻辑前，先确认或补充对应测试用例，再写实现。',
        enabled: false,
        builtin: true,
        createdAt: 0,
        updatedAt: 0,
      ),
    ];
    for (final skill in builtins) {
      if (_skills.containsKey(skill.id)) continue;
      _skills[skill.id] = skill.copyWith(updatedAt: now);
    }
  }

  // ---- 插件 ----

  List<PluginInfo> listPlugins() {
    final items = _plugins.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return items;
  }

  /// 从本地目录读取 `plugin.json` 并复制到插件沙箱目录。
  Future<PluginInfo> installPlugin(PluginInstallParams params) async {
    final sourceDir = Directory(params.path);
    final manifestFile = File(
      '${sourceDir.path}${Platform.pathSeparator}plugin.json',
    );
    if (!await manifestFile.exists()) {
      throw const ExtensionException(
        PortErrorCode.invalidParams,
        '插件目录缺少 plugin.json',
      );
    }
    final decoded = jsonDecode(await manifestFile.readAsString());
    if (decoded is! Map) {
      throw const ExtensionException(
        PortErrorCode.invalidParams,
        'plugin.json 格式错误',
      );
    }
    final PluginManifest manifest;
    try {
      manifest = PluginManifest.fromJson(decoded.cast<String, Object?>());
    } on FormatException catch (error) {
      throw ExtensionException(PortErrorCode.invalidParams, error.message);
    }
    _validateManifest(manifest);
    final targetDir = Directory(
      '$_pluginsDir${Platform.pathSeparator}${manifest.id}',
    );
    if (await targetDir.exists()) await targetDir.delete(recursive: true);
    await _copyDirectory(sourceDir, targetDir);
    final info = PluginInfo(
      manifest: manifest,
      enabled: true,
      source: 'local',
      installedAt: _now(),
    );
    _plugins[manifest.id] = info;
    await _persist();
    return info;
  }

  Future<PluginInfo> setPluginEnabled(PluginSetEnabledParams params) async {
    final plugin = _requirePlugin(params.id);
    final updated = plugin.copyWith(enabled: params.enabled);
    _plugins[plugin.id] = updated;
    await _persist();
    return updated;
  }

  Future<void> uninstallPlugin(String id) async {
    _requirePlugin(id);
    _plugins.remove(id);
    final dir = Directory('$_pluginsDir${Platform.pathSeparator}$id');
    if (await dir.exists()) await dir.delete(recursive: true);
    await _persist();
  }

  /// 注入所有 Agent 回合的附加说明：启用的插件与启用的 Skills。
  List<String> promptInstructions() {
    final parts = <String>[];
    for (final plugin in listPlugins()) {
      if (!plugin.enabled) continue;
      final text = plugin.manifest.instructions.trim();
      if (text.isNotEmpty) parts.add(text);
    }
    final skills = _skills.values.where((skill) => skill.enabled).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    for (final skill in skills) {
      final text = skill.instructions.trim();
      if (text.isNotEmpty) parts.add('## Skill: ${skill.name}\n$text');
    }
    return parts;
  }

  /// 注入所有 Agent 进程的环境变量（来自启用的插件）。
  Map<String, String> agentEnvironment() {
    final env = <String, String>{};
    for (final plugin in listPlugins()) {
      if (!plugin.enabled) continue;
      env.addAll(plugin.manifest.env);
    }
    return env;
  }

  // ---- Skills ----

  List<SkillInfo> listSkills() {
    final items = _skills.values.toList()
      ..sort((a, b) {
        if (a.builtin != b.builtin) return a.builtin ? -1 : 1;
        return a.name.compareTo(b.name);
      });
    return items;
  }

  Future<SkillInfo> createSkill(SkillCreateParams params) async {
    final name = params.name.trim();
    final instructions = params.instructions.trim();
    if (name.isEmpty || instructions.isEmpty) {
      throw const ExtensionException(
        PortErrorCode.invalidParams,
        'Skill 需要名称与说明',
      );
    }
    final now = _now();
    final skill = SkillInfo(
      id: 's-${now.toRadixString(36)}-${++_sequence}',
      name: name,
      description: params.description.trim(),
      instructions: instructions,
      enabled: params.enabled,
      builtin: false,
      createdAt: now,
      updatedAt: now,
    );
    _skills[skill.id] = skill;
    await _persist();
    return skill;
  }

  Future<SkillInfo> updateSkill(SkillUpdateParams params) async {
    final existing = _requireSkill(params.id);
    final name = params.name?.trim();
    if (name != null && name.isEmpty) {
      throw const ExtensionException(
        PortErrorCode.invalidParams,
        'Skill 名称不能为空',
      );
    }
    final instructions = params.instructions?.trim();
    if (instructions != null && instructions.isEmpty) {
      throw const ExtensionException(
        PortErrorCode.invalidParams,
        'Skill 说明不能为空',
      );
    }
    final updated = existing.copyWith(
      name: name,
      description: params.description?.trim(),
      instructions: instructions,
      enabled: params.enabled,
      updatedAt: _now(),
    );
    _skills[updated.id] = updated;
    await _persist();
    return updated;
  }

  Future<void> deleteSkill(String id) async {
    final existing = _requireSkill(id);
    if (existing.builtin) {
      throw const ExtensionException(
        PortErrorCode.invalidParams,
        '内置 Skill 不能删除',
      );
    }
    _skills.remove(id);
    await _persist();
  }

  // ---- MCP ----

  List<McpServerInfo> listMcpServers() {
    final items = _mcpServers.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return items;
  }

  Future<McpServerInfo> createMcpServer(McpServerCreateParams params) async {
    final name = params.name.trim();
    final command = params.command.trim();
    if (name.isEmpty || command.isEmpty) {
      throw const ExtensionException(
        PortErrorCode.invalidParams,
        'MCP 服务器需要名称与命令',
      );
    }
    final now = _now();
    final server = McpServerInfo(
      id: 'm-${now.toRadixString(36)}-${++_sequence}',
      name: name,
      command: command,
      args: params.args,
      env: params.env,
      enabled: params.enabled,
      createdAt: now,
      updatedAt: now,
    );
    _mcpServers[server.id] = server;
    await _persist();
    return server;
  }

  Future<McpServerInfo> updateMcpServer(McpServerUpdateParams params) async {
    final existing = _requireMcp(params.id);
    final name = params.name?.trim();
    if (name != null && name.isEmpty) {
      throw const ExtensionException(PortErrorCode.invalidParams, 'MCP 名称不能为空');
    }
    final command = params.command?.trim();
    if (command != null && command.isEmpty) {
      throw const ExtensionException(PortErrorCode.invalidParams, 'MCP 命令不能为空');
    }
    final updated = existing.copyWith(
      name: name,
      command: command,
      args: params.args,
      env: params.env,
      enabled: params.enabled,
      updatedAt: _now(),
    );
    _mcpServers[updated.id] = updated;
    await _persist();
    return updated;
  }

  Future<void> deleteMcpServer(String id) async {
    _requireMcp(id);
    _mcpServers.remove(id);
    await _persist();
  }

  // ---- Bots ----

  List<BotInfo> listBots() {
    final items = _bots.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return items;
  }

  Future<BotInfo> createBot(BotCreateParams params) async {
    final name = params.name.trim();
    if (name.isEmpty) {
      throw const ExtensionException(PortErrorCode.invalidParams, 'Bot 名称不能为空');
    }
    final now = _now();
    final bot = BotInfo(
      id: 'b-${now.toRadixString(36)}-${++_sequence}',
      name: name,
      role: params.role.trim(),
      enabled: params.enabled,
      createdAt: now,
      updatedAt: now,
    );
    _bots[bot.id] = bot;
    await _persist();
    return bot;
  }

  Future<BotInfo> updateBot(BotUpdateParams params) async {
    final existing = _requireBot(params.id);
    final name = params.name?.trim();
    if (name != null && name.isEmpty) {
      throw const ExtensionException(PortErrorCode.invalidParams, 'Bot 名称不能为空');
    }
    final updated = existing.copyWith(
      name: name,
      role: params.role?.trim(),
      enabled: params.enabled,
      updatedAt: _now(),
    );
    _bots[updated.id] = updated;
    await _persist();
    return updated;
  }

  Future<void> deleteBot(String id) async {
    _requireBot(id);
    _bots.remove(id);
    await _persist();
  }

  // ---- Marketplace ----

  List<MarketplaceItem> listMarketplace() => List.unmodifiable(_catalog);

  Future<MarketplaceInstallResult> installMarketplaceItem(
    MarketplaceInstallParams params,
  ) async {
    MarketplaceItem? item;
    for (final candidate in _catalog) {
      if (candidate.id == params.id) {
        item = candidate;
        break;
      }
    }
    if (item == null) {
      throw ExtensionException(
        PortErrorCode.notFound,
        'No such marketplace item: ${params.id}',
      );
    }
    final now = _now();
    switch (item.kind) {
      case MarketplaceItemKind.plugin:
        final manifest = PluginManifest(
          id: item.id,
          name: item.name,
          version: item.version,
          description: item.description,
          instructions: item.instructions,
          env: item.env,
        );
        final dir = Directory(
          '$_pluginsDir${Platform.pathSeparator}${item.id}',
        );
        await dir.create(recursive: true);
        await File('${dir.path}${Platform.pathSeparator}plugin.json')
            .writeAsString(jsonEncode(manifest.toJson()));
        _plugins[item.id] = PluginInfo(
          manifest: manifest,
          enabled: true,
          source: 'catalog',
          installedAt: now,
        );
      case MarketplaceItemKind.skill:
        final id = 'skill-${item.id}';
        if (!_skills.containsKey(id)) {
          _skills[id] = SkillInfo(
            id: id,
            name: item.name,
            description: item.description,
            instructions: item.instructions,
            enabled: true,
            builtin: false,
            createdAt: now,
            updatedAt: now,
          );
        }
    }
    await _persist();
    return MarketplaceInstallResult(
      id: item.id,
      kind: item.kind,
      name: item.name,
    );
  }

  // ---- 校验与持久化 ----

  void _validateManifest(PluginManifest manifest) {
    if (!RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$').hasMatch(manifest.id)) {
      throw const ExtensionException(
        PortErrorCode.invalidParams,
        '插件 id 只能包含小写字母、数字、连字符与下划线',
      );
    }
    if (manifest.name.trim().isEmpty) {
      throw const ExtensionException(PortErrorCode.invalidParams, '插件名称不能为空');
    }
  }

  Future<void> _copyDirectory(Directory source, Directory target) async {
    await target.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final name = entity.uri.pathSegments
          .where((part) => part.isNotEmpty)
          .last;
      if (name == '.git' || name == '.dart_tool') continue;
      final destination = '${target.path}${Platform.pathSeparator}$name';
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(destination));
      } else if (entity is File) {
        await entity.copy(destination);
      }
    }
  }

  PluginInfo _requirePlugin(String id) {
    final plugin = _plugins[id];
    if (plugin == null) {
      throw ExtensionException(PortErrorCode.notFound, 'No such plugin: $id');
    }
    return plugin;
  }

  SkillInfo _requireSkill(String id) {
    final skill = _skills[id];
    if (skill == null) {
      throw ExtensionException(PortErrorCode.notFound, 'No such skill: $id');
    }
    return skill;
  }

  McpServerInfo _requireMcp(String id) {
    final server = _mcpServers[id];
    if (server == null) {
      throw ExtensionException(
        PortErrorCode.notFound,
        'No such MCP server: $id',
      );
    }
    return server;
  }

  BotInfo _requireBot(String id) {
    final bot = _bots[id];
    if (bot == null) {
      throw ExtensionException(PortErrorCode.notFound, 'No such bot: $id');
    }
    return bot;
  }

  Future<void> _persist() async {
    final file = File(_storePath);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp-$pid');
    await temporary.writeAsString(
      jsonEncode({
        'plugins': listPlugins().map((plugin) => plugin.toJson()).toList(),
        'skills': listSkills().map((skill) => skill.toJson()).toList(),
        'mcpServers': listMcpServers()
            .map((server) => server.toJson())
            .toList(),
        'bots': listBots().map((bot) => bot.toJson()).toList(),
      }),
    );
    await temporary.rename(file.path);
  }
}
