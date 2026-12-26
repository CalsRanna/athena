/// 扩展生态契约：插件、Skills、MCP 服务器、Bots 与本地 Marketplace。
library;

import 'json.dart';

Map<String, String> _stringMap(JsonMap json, String key) {
  final raw = jsonMapOrNull(json, key);
  if (raw == null) return const {};
  return {
    for (final entry in raw.entries)
      if (entry.value != null) entry.key: '${entry.value}',
  };
}

/// 插件 manifest（`plugin.json`）。
class PluginManifest {
  const PluginManifest({
    required this.id,
    required this.name,
    required this.version,
    this.description,
    this.instructions = '',
    this.env = const {},
    this.main,
  });

  factory PluginManifest.fromJson(JsonMap json) => PluginManifest(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    version: jsonStringOrNull(json, 'version') ?? '1.0.0',
    description: jsonStringOrNull(json, 'description'),
    instructions: jsonStringOrNull(json, 'instructions') ?? '',
    env: _stringMap(json, 'env'),
    main: jsonStringOrNull(json, 'main'),
  );

  final String id;
  final String name;
  final String version;
  final String? description;

  /// 启用后附加到所有 Agent 回合提示词前的说明。
  final String instructions;

  /// 启用后注入所有 Agent 进程的环境变量。
  final Map<String, String> env;

  /// 可选的插件脚本入口文件名（位于插件目录内）。
  final String? main;

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'version': version,
    ...withOptional({}, 'description', description),
    if (instructions.isNotEmpty) 'instructions': instructions,
    if (env.isNotEmpty) 'env': env,
    ...withOptional({}, 'main', main),
  };
}

/// 已安装插件。
class PluginInfo {
  const PluginInfo({
    required this.manifest,
    required this.enabled,
    required this.source,
    required this.installedAt,
  });

  factory PluginInfo.fromJson(JsonMap json) => PluginInfo(
    manifest: PluginManifest.fromJson(json),
    enabled: json['enabled'] != false,
    source: jsonStringOrNull(json, 'source') ?? 'local',
    installedAt: jsonIntOrNull(json, 'installedAt') ?? 0,
  );

  final PluginManifest manifest;

  /// local（本地文件夹安装）/ catalog（Marketplace 安装）。
  final bool enabled;
  final String source;
  final int installedAt;

  String get id => manifest.id;
  String get name => manifest.name;

  PluginInfo copyWith({bool? enabled}) => PluginInfo(
    manifest: manifest,
    enabled: enabled ?? this.enabled,
    source: source,
    installedAt: installedAt,
  );

  JsonMap toJson() => {
    ...manifest.toJson(),
    'enabled': enabled,
    'source': source,
    'installedAt': installedAt,
  };
}

/// `plugins.install` 参数：从本地插件目录安装。
class PluginInstallParams {
  const PluginInstallParams({required this.path});

  factory PluginInstallParams.fromJson(JsonMap json) =>
      PluginInstallParams(path: jsonString(json, 'path'));

  final String path;

  JsonMap toJson() => {'path': path};
}

/// `plugins.setEnabled` / `skills.*` / `mcp.*` / `bots.*` 通用 id 参数。
class ExtensionIdParams {
  const ExtensionIdParams({required this.id});

  factory ExtensionIdParams.fromJson(JsonMap json) =>
      ExtensionIdParams(id: jsonString(json, 'id'));

  final String id;

  JsonMap toJson() => {'id': id};
}

/// `plugins.setEnabled` 参数。
class PluginSetEnabledParams {
  const PluginSetEnabledParams({required this.id, required this.enabled});

  factory PluginSetEnabledParams.fromJson(JsonMap json) =>
      PluginSetEnabledParams(
        id: jsonString(json, 'id'),
        enabled: jsonBool(json, 'enabled'),
      );

  final String id;
  final bool enabled;

  JsonMap toJson() => {'id': id, 'enabled': enabled};
}

/// 一个 Skill。
class SkillInfo {
  const SkillInfo({
    required this.id,
    required this.name,
    required this.description,
    required this.instructions,
    required this.enabled,
    required this.builtin,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SkillInfo.fromJson(JsonMap json) => SkillInfo(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    description: jsonStringOrNull(json, 'description') ?? '',
    instructions: jsonString(json, 'instructions'),
    enabled: json['enabled'] != false,
    builtin: json['builtin'] == true,
    createdAt: jsonIntOrNull(json, 'createdAt') ?? 0,
    updatedAt: jsonIntOrNull(json, 'updatedAt') ?? 0,
  );

  final String id;
  final String name;
  final String description;
  final String instructions;
  final bool enabled;
  final bool builtin;
  final int createdAt;
  final int updatedAt;

  SkillInfo copyWith({
    String? name,
    String? description,
    String? instructions,
    bool? enabled,
    int? updatedAt,
  }) => SkillInfo(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    instructions: instructions ?? this.instructions,
    enabled: enabled ?? this.enabled,
    builtin: builtin,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'instructions': instructions,
    'enabled': enabled,
    if (builtin) 'builtin': true,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

/// `skills.create` 参数。
class SkillCreateParams {
  const SkillCreateParams({
    required this.name,
    this.description = '',
    required this.instructions,
    this.enabled = true,
  });

  factory SkillCreateParams.fromJson(JsonMap json) => SkillCreateParams(
    name: jsonString(json, 'name'),
    description: jsonStringOrNull(json, 'description') ?? '',
    instructions: jsonString(json, 'instructions'),
    enabled: json['enabled'] != false,
  );

  final String name;
  final String description;
  final String instructions;
  final bool enabled;

  JsonMap toJson() => {
    'name': name,
    if (description.isNotEmpty) 'description': description,
    'instructions': instructions,
    if (!enabled) 'enabled': false,
  };
}

/// `skills.update` 参数。
class SkillUpdateParams {
  const SkillUpdateParams({
    required this.id,
    this.name,
    this.description,
    this.instructions,
    this.enabled,
  });

  factory SkillUpdateParams.fromJson(JsonMap json) => SkillUpdateParams(
    id: jsonString(json, 'id'),
    name: jsonStringOrNull(json, 'name'),
    description: jsonStringOrNull(json, 'description'),
    instructions: jsonStringOrNull(json, 'instructions'),
    enabled: jsonBoolOrNull(json, 'enabled'),
  );

  final String id;
  final String? name;
  final String? description;
  final String? instructions;
  final bool? enabled;

  JsonMap toJson() => {
    'id': id,
    ...withOptional({}, 'name', name),
    ...withOptional({}, 'description', description),
    ...withOptional({}, 'instructions', instructions),
    ...withOptional({}, 'enabled', enabled),
  };
}

/// 一个 MCP 服务器配置。
class McpServerInfo {
  const McpServerInfo({
    required this.id,
    required this.name,
    required this.command,
    required this.args,
    required this.env,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
  });

  factory McpServerInfo.fromJson(JsonMap json) => McpServerInfo(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    command: jsonString(json, 'command'),
    args: [
      for (final item in jsonListOrNull(json, 'args') ?? const []) '$item',
    ],
    env: _stringMap(json, 'env'),
    enabled: json['enabled'] != false,
    createdAt: jsonIntOrNull(json, 'createdAt') ?? 0,
    updatedAt: jsonIntOrNull(json, 'updatedAt') ?? 0,
  );

  final String id;
  final String name;
  final String command;
  final List<String> args;
  final Map<String, String> env;
  final bool enabled;
  final int createdAt;
  final int updatedAt;

  McpServerInfo copyWith({
    String? name,
    String? command,
    List<String>? args,
    Map<String, String>? env,
    bool? enabled,
    int? updatedAt,
  }) => McpServerInfo(
    id: id,
    name: name ?? this.name,
    command: command ?? this.command,
    args: args ?? this.args,
    env: env ?? this.env,
    enabled: enabled ?? this.enabled,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'command': command,
    if (args.isNotEmpty) 'args': args,
    if (env.isNotEmpty) 'env': env,
    'enabled': enabled,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

/// `mcp.create` 参数。
class McpServerCreateParams {
  const McpServerCreateParams({
    required this.name,
    required this.command,
    this.args = const [],
    this.env = const {},
    this.enabled = true,
  });

  factory McpServerCreateParams.fromJson(JsonMap json) => McpServerCreateParams(
    name: jsonString(json, 'name'),
    command: jsonString(json, 'command'),
    args: [
      for (final item in jsonListOrNull(json, 'args') ?? const []) '$item',
    ],
    env: _stringMap(json, 'env'),
    enabled: json['enabled'] != false,
  );

  final String name;
  final String command;
  final List<String> args;
  final Map<String, String> env;
  final bool enabled;

  JsonMap toJson() => {
    'name': name,
    'command': command,
    if (args.isNotEmpty) 'args': args,
    if (env.isNotEmpty) 'env': env,
    if (!enabled) 'enabled': false,
  };
}

/// `mcp.update` 参数。
class McpServerUpdateParams {
  const McpServerUpdateParams({
    required this.id,
    this.name,
    this.command,
    this.args,
    this.env,
    this.enabled,
  });

  factory McpServerUpdateParams.fromJson(JsonMap json) => McpServerUpdateParams(
    id: jsonString(json, 'id'),
    name: jsonStringOrNull(json, 'name'),
    command: jsonStringOrNull(json, 'command'),
    args: jsonListOrNull(json, 'args')?.map((item) => '$item').toList(),
    env: jsonMapOrNull(json, 'env') == null ? null : _stringMap(json, 'env'),
    enabled: jsonBoolOrNull(json, 'enabled'),
  );

  final String id;
  final String? name;
  final String? command;
  final List<String>? args;
  final Map<String, String>? env;
  final bool? enabled;

  JsonMap toJson() => {
    'id': id,
    ...withOptional({}, 'name', name),
    ...withOptional({}, 'command', command),
    ...withOptional({}, 'args', args),
    ...withOptional({}, 'env', env),
    ...withOptional({}, 'enabled', enabled),
  };
}

/// 一个 Bot 角色。
class BotInfo {
  const BotInfo({
    required this.id,
    required this.name,
    required this.role,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
  });

  factory BotInfo.fromJson(JsonMap json) => BotInfo(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    role: jsonStringOrNull(json, 'role') ?? '',
    enabled: json['enabled'] != false,
    createdAt: jsonIntOrNull(json, 'createdAt') ?? 0,
    updatedAt: jsonIntOrNull(json, 'updatedAt') ?? 0,
  );

  final String id;
  final String name;
  final String role;
  final bool enabled;
  final int createdAt;
  final int updatedAt;

  BotInfo copyWith({
    String? name,
    String? role,
    bool? enabled,
    int? updatedAt,
  }) => BotInfo(
    id: id,
    name: name ?? this.name,
    role: role ?? this.role,
    enabled: enabled ?? this.enabled,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'role': role,
    'enabled': enabled,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

/// `bots.create` 参数。
class BotCreateParams {
  const BotCreateParams({
    required this.name,
    this.role = '',
    this.enabled = true,
  });

  factory BotCreateParams.fromJson(JsonMap json) => BotCreateParams(
    name: jsonString(json, 'name'),
    role: jsonStringOrNull(json, 'role') ?? '',
    enabled: json['enabled'] != false,
  );

  final String name;
  final String role;
  final bool enabled;

  JsonMap toJson() => {
    'name': name,
    if (role.isNotEmpty) 'role': role,
    if (!enabled) 'enabled': false,
  };
}

/// `bots.update` 参数。
class BotUpdateParams {
  const BotUpdateParams({required this.id, this.name, this.role, this.enabled});

  factory BotUpdateParams.fromJson(JsonMap json) => BotUpdateParams(
    id: jsonString(json, 'id'),
    name: jsonStringOrNull(json, 'name'),
    role: jsonStringOrNull(json, 'role'),
    enabled: jsonBoolOrNull(json, 'enabled'),
  );

  final String id;
  final String? name;
  final String? role;
  final bool? enabled;

  JsonMap toJson() => {
    'id': id,
    ...withOptional({}, 'name', name),
    ...withOptional({}, 'role', role),
    ...withOptional({}, 'enabled', enabled),
  };
}

/// Marketplace 条目类型。
enum MarketplaceItemKind {
  plugin('plugin'),
  skill('skill');

  const MarketplaceItemKind(this.wireName);

  final String wireName;

  static MarketplaceItemKind fromWire(String value) => switch (value) {
    'plugin' => plugin,
    'skill' => skill,
    _ => throw FormatException('Unknown marketplace item kind: $value'),
  };
}

/// Marketplace 中的可安装条目（当前为内置目录）。
class MarketplaceItem {
  const MarketplaceItem({
    required this.id,
    required this.kind,
    required this.name,
    required this.description,
    required this.version,
    this.instructions = '',
    this.env = const {},
  });

  factory MarketplaceItem.fromJson(JsonMap json) => MarketplaceItem(
    id: jsonString(json, 'id'),
    kind: MarketplaceItemKind.fromWire(jsonString(json, 'kind')),
    name: jsonString(json, 'name'),
    description: jsonStringOrNull(json, 'description') ?? '',
    version: jsonStringOrNull(json, 'version') ?? '1.0.0',
    instructions: jsonStringOrNull(json, 'instructions') ?? '',
    env: _stringMap(json, 'env'),
  );

  final String id;
  final MarketplaceItemKind kind;
  final String name;
  final String description;
  final String version;
  final String instructions;
  final Map<String, String> env;

  JsonMap toJson() => {
    'id': id,
    'kind': kind.wireName,
    'name': name,
    'description': description,
    'version': version,
    if (instructions.isNotEmpty) 'instructions': instructions,
    if (env.isNotEmpty) 'env': env,
  };
}

/// `marketplace.install` 参数。
class MarketplaceInstallParams {
  const MarketplaceInstallParams({required this.id});

  factory MarketplaceInstallParams.fromJson(JsonMap json) =>
      MarketplaceInstallParams(id: jsonString(json, 'id'));

  final String id;

  JsonMap toJson() => {'id': id};
}

/// `marketplace.install` 结果。
class MarketplaceInstallResult {
  const MarketplaceInstallResult({
    required this.id,
    required this.kind,
    required this.name,
  });

  factory MarketplaceInstallResult.fromJson(JsonMap json) =>
      MarketplaceInstallResult(
        id: jsonString(json, 'id'),
        kind: MarketplaceItemKind.fromWire(jsonString(json, 'kind')),
        name: jsonString(json, 'name'),
      );

  final String id;
  final MarketplaceItemKind kind;
  final String name;

  JsonMap toJson() => {'id': id, 'kind': kind.wireName, 'name': name};
}
