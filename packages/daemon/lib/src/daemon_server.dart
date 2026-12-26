import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:athena_plugin_host/athena_plugin_host.dart';
import 'package:athena_remote_host/athena_remote_host.dart';

import 'artifacts.dart';
import 'native/browser.dart';
import 'native/computer.dart';
import 'native/device.dart';
import 'discovery.dart';
import 'routines.dart';
import 'workflows.dart';

/// 本地 daemon：承载 [AgentHost]，经 WebSocket 提供 port-rpc 接口。
///
/// 连接地址为 `ws://<host>:<port>/ws`，需要 `Authorization: Bearer <token>` 请求头。
/// 只移植了 M0 需要的会话方法；事件广播给所有已连接客户端。
class DaemonServer {
  DaemonServer._({
    required this._http,
    required this._host,
    required this._token,
    required this._agentHost,
    required this._ownsHost,
    required this._routines,
    required this._workflows,
    required this._artifacts,
    required this._extensions,
    required this._remoteBindAddress,
    required this._remotePort,
    required this._relayUrl,
    required this._relayToken,
    required this._sshTargets,
    required this._reportsDir,
    required this._updateFeedPath,
    required this._updatesDir,
    required this._opener,
  });

  static Future<DaemonServer> start({
    String host = '127.0.0.1',
    int port = 0,
    String? token,
    AgentHost? agentHost,
    RoutineScheduler? routines,
    String? routineStorePath,
    WorkflowEngine? workflows,
    String? workflowStorePath,
    ArtifactStore? artifacts,
    String? artifactStorePath,
    String? artifactExportDir,
    String? artifactPublishedDir,
    ExtensionRegistry? extensions,
    String? extensionsDir,
    String remoteBindAddress = '0.0.0.0',
    int remotePort = 0,
    String? relayUrl,
    String? relayToken,
    SshTargetManager? sshTargets,
    String? sshTargetsPath,
    String? reportsDir,
    String? updateFeedPath,
    String? updatesDir,
    Future<ProcessResult> Function(String executable, List<String> args)?
    opener,
  }) async {
    final http = await HttpServer.bind(host, port);
    final registry =
        extensions ??
        ExtensionRegistry(
          directory:
              extensionsDir ??
              '${athenaHome()}${Platform.pathSeparator}extensions',
        );
    await registry.load();
    final resolvedHost = agentHost ?? _createDefaultHost(registry);
    final scheduler =
        routines ??
        RoutineScheduler(host: resolvedHost, storePath: routineStorePath);
    await scheduler.load();
    scheduler.start();
    final engine =
        workflows ??
        WorkflowEngine(host: resolvedHost, storePath: workflowStorePath);
    await engine.load();
    engine.start();
    final store =
        artifacts ??
        ArtifactStore(
          storePath: artifactStorePath,
          exportDir: artifactExportDir,
          publishedDir: artifactPublishedDir,
        );
    await store.load();
    final targets =
        sshTargets ??
        SshTargetManager(
          storePath:
              sshTargetsPath ??
              '${athenaHome()}${Platform.pathSeparator}ssh_targets.json',
        );
    await targets.load();
    final server = DaemonServer._(
      http: http,
      host: host,
      token: token ?? generateDaemonToken(),
      agentHost: resolvedHost,
      ownsHost: agentHost == null,
      routines: scheduler,
      workflows: engine,
      artifacts: store,
      extensions: registry,
      remoteBindAddress: remoteBindAddress,
      remotePort: remotePort,
      relayUrl: relayUrl,
      relayToken: relayToken,
      sshTargets: targets,
      reportsDir:
          reportsDir ?? '${athenaHome()}${Platform.pathSeparator}reports',
      updateFeedPath: updateFeedPath,
      updatesDir:
          updatesDir ?? '${athenaHome()}${Platform.pathSeparator}updates',
      opener: opener ?? _defaultOpener,
    );
    server._eventsSubscription = server._agentHost.events.listen(
      server._broadcast,
    );
    server._workflowSubscription = engine.updates.listen(
      (run) => server._broadcast(WorkflowRunEvent(run: run)),
    );
    server._httpSubscription = server._http.listen(
      server._handleHttp,
      onError: (Object _) {},
      cancelOnError: false,
    );
    return server;
  }

  final HttpServer _http;
  final String _host;
  final String _token;
  final AgentHost _agentHost;
  final bool _ownsHost;
  final RoutineScheduler _routines;
  final WorkflowEngine _workflows;
  final ArtifactStore _artifacts;
  final ExtensionRegistry _extensions;
  final String _remoteBindAddress;
  final int _remotePort;
  String? _relayUrl;
  String? _relayToken;
  RemoteHost? _remote;
  final SshTargetManager _sshTargets;
  final String _reportsDir;
  final String? _updateFeedPath;
  final String _updatesDir;
  final Future<ProcessResult> Function(String executable, List<String> args)
  _opener;
  int _reportSequence = 0;
  final BrowserSession _browser = BrowserSession();
  final DeviceTools _deviceTools = DeviceTools();
  final ComputerTools _computerTools = ComputerTools();
  late final StreamSubscription<HostEvent> _eventsSubscription;
  late final StreamSubscription<WorkflowRun> _workflowSubscription;
  late final StreamSubscription<HttpRequest> _httpSubscription;
  final Set<WebSocket> _sockets = {};
  bool _closed = false;

  String get host => _host;

  int get port => _http.port;

  String get token => _token;

  AgentHost get agentHost => _agentHost;

  RoutineScheduler get routines => _routines;

  WorkflowEngine get workflows => _workflows;

  ArtifactStore get artifacts => _artifacts;

  ExtensionRegistry get extensions => _extensions;

  Uri get wsUri => Uri(scheme: 'ws', host: _host, port: port, path: '/ws');

  Future<void> _handleHttp(HttpRequest request) async {
    if (_closed) {
      await request.response.close();
      return;
    }
    if (request.method == 'GET' && request.uri.path.startsWith('/p/')) {
      await _servePublished(request);
      return;
    }
    if (request.uri.path != '/ws') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    final authorization = request.headers.value(
      HttpHeaders.authorizationHeader,
    );
    if (authorization != 'Bearer $_token') {
      request.response.statusCode = HttpStatus.unauthorized;
      await request.response.close();
      return;
    }
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }
    final WebSocket socket;
    try {
      socket = await WebSocketTransformer.upgrade(request);
    } on Object {
      return;
    }
    if (_closed) {
      await socket.close();
      return;
    }
    _sockets.add(socket);
    socket.listen(
      (Object? data) => _handleMessage(socket, data),
      onDone: () => _sockets.remove(socket),
      onError: (Object _) => _sockets.remove(socket),
      cancelOnError: true,
    );
  }

  Future<void> _servePublished(HttpRequest request) async {
    final id = request.uri.path.substring('/p/'.length);
    final html = await _artifacts.publishedHtml(id);
    if (html == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    request.response.headers.contentType = ContentType(
      'text',
      'html',
      charset: 'utf-8',
    );
    request.response.write(html);
    await request.response.close();
  }

  void _handleMessage(WebSocket socket, Object? data) {
    if (data is! String) return;
    final ToPortMessage message;
    try {
      message = ToPortMessage.decode(jsonDecode(data));
    } on Object {
      return;
    }
    switch (message) {
      case PortRequest(:final id, :final method, :final params):
        _handleRequest(socket, id, method, params);
      case PortNotify():
        break;
    }
  }

  Future<void> _handleRequest(
    WebSocket socket,
    int id,
    String method,
    Object? rawParams,
  ) async {
    FromPortMessage response;
    try {
      final params = rawParams == null
          ? const <String, Object?>{}
          : jsonValueMap(rawParams, r'$.params');
      response = PortResponse(id: id, result: await _dispatch(method, params));
    } on HostException catch (error) {
      response = PortErrorResponse(
        id: id,
        error: PortError.fromCode(error.code, error.message),
      );
    } on ExtensionException catch (error) {
      response = PortErrorResponse(
        id: id,
        error: PortError.fromCode(error.code, error.message),
      );
    } on BrowserException catch (error) {
      response = PortErrorResponse(
        id: id,
        error: PortError.fromCode(PortErrorCode.invalidParams, error.message),
      );
    } on ComputerException catch (error) {
      response = PortErrorResponse(
        id: id,
        error: PortError.fromCode(PortErrorCode.internal, error.message),
      );
    } on FormatException catch (error) {
      response = PortErrorResponse(
        id: id,
        error: PortError.fromCode(PortErrorCode.invalidParams, error.message),
      );
    } on Object catch (error) {
      response = PortErrorResponse(
        id: id,
        error: PortError.fromCode(PortErrorCode.internal, error.toString()),
      );
    }
    _send(socket, response);
  }

  Future<ProblemReportResult> _createReport(
    ProblemReportCreateParams params,
  ) async {
    final title = params.title.trim();
    final details = params.details.trim();
    if (title.isEmpty || details.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '问题报告需要标题与详细描述');
    }
    final now = _nowMillis();
    final id = 'r-${now.toRadixString(36)}-${++_reportSequence}';
    final directory = Directory(_reportsDir);
    await directory.create(recursive: true);
    final file = File('${directory.path}${Platform.pathSeparator}$id.md');
    final buffer = StringBuffer()
      ..writeln('# $title')
      ..writeln()
      ..writeln('- id: $id')
      ..writeln(
        '- time: ${DateTime.fromMillisecondsSinceEpoch(now).toIso8601String()}',
      )
      ..writeln('- athena: $athenaVersion');
    for (final entry in params.context.entries) {
      buffer.writeln('- ${entry.key}: ${entry.value}');
    }
    buffer
      ..writeln()
      ..writeln(details);
    await file.writeAsString(buffer.toString(), flush: true);
    return ProblemReportResult(id: id, path: file.path, createdAt: now);
  }

  Future<UpdateStatus> _checkUpdate() async {
    final source =
        _updateFeedPath ??
        Platform.environment['ATHENA_UPDATE_FEED'] ??
        '${athenaHome()}${Platform.pathSeparator}update_feed.json';
    try {
      final String raw;
      if (source.startsWith('http://') || source.startsWith('https://')) {
        final client = HttpClient();
        try {
          final request = await client.getUrl(Uri.parse(source));
          final response = await request.close().timeout(
            const Duration(seconds: 10),
          );
          if (response.statusCode != 200) {
            return UpdateStatus(
              currentVersion: athenaVersion,
              latestVersion: null,
              available: false,
              notes: null,
              url: null,
              error: '更新源返回 HTTP ${response.statusCode}',
            );
          }
          raw = await response.transform(utf8.decoder).join();
        } finally {
          client.close(force: true);
        }
      } else {
        final file = File(source);
        if (!await file.exists()) {
          return UpdateStatus(
            currentVersion: athenaVersion,
            latestVersion: null,
            available: false,
            notes: null,
            url: null,
            error: '未找到更新源：$source',
          );
        }
        raw = await file.readAsString();
      }
      final decoded = jsonValueMap(jsonDecode(raw), 'update feed');
      final latest = jsonString(decoded, 'version');
      final notes = jsonStringOrNull(decoded, 'notes');
      final url = jsonStringOrNull(decoded, 'url');
      return UpdateStatus(
        currentVersion: athenaVersion,
        latestVersion: latest,
        available: _isNewerVersion(latest, athenaVersion),
        notes: notes,
        url: url,
        error: null,
      );
    } on Object catch (error) {
      return UpdateStatus(
        currentVersion: athenaVersion,
        latestVersion: null,
        available: false,
        notes: null,
        url: null,
        error: formatPortErrorMessage(error),
      );
    }
  }

  Future<UpdateDownloadResult> _downloadUpdate(
    UpdateDownloadParams params,
  ) async {
    final uri = Uri.tryParse(params.url.trim());
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const HostException(
        PortErrorCode.invalidParams,
        '更新地址必须是 http 或 https URL',
      );
    }
    var fileName = params.fileName?.trim() ?? '';
    if (fileName.isEmpty) {
      final segments = uri.pathSegments.where((part) => part.isNotEmpty);
      fileName = segments.isEmpty ? 'athena-update.bin' : segments.last;
    }
    fileName = fileName.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
    if (fileName.isEmpty || fileName == '.' || fileName == '..') {
      fileName = 'athena-update.bin';
    }
    final directory = Directory(_updatesDir);
    await directory.create(recursive: true);
    final file = File('${directory.path}${Platform.pathSeparator}$fileName');
    final client = HttpClient();
    try {
      final request = await client.getUrl(uri);
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != 200) {
        throw HostException(
          PortErrorCode.internal,
          '下载失败：HTTP ${response.statusCode}',
        );
      }
      final sink = file.openWrite();
      var size = 0;
      try {
        await for (final chunk in response) {
          size += chunk.length;
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      return UpdateDownloadResult(path: file.path, sizeBytes: size);
    } on HostException {
      rethrow;
    } on Object catch (error) {
      throw HostException(
        PortErrorCode.internal,
        '下载失败：${formatPortErrorMessage(error)}',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<UpdateApplyResult> _applyUpdate(UpdateApplyParams params) async {
    final absoluteUpdates = Directory(_updatesDir).absolute.path;
    final file = File(params.path).absolute;
    final parent = file.parent.path;
    if (parent != absoluteUpdates ||
        !file.path.startsWith('$absoluteUpdates${Platform.pathSeparator}')) {
      throw const HostException(PortErrorCode.invalidParams, '只能打开已下载到更新目录的文件');
    }
    if (!await file.exists()) {
      throw const HostException(PortErrorCode.notFound, '更新文件不存在');
    }
    final String executable;
    final List<String> args;
    if (Platform.isMacOS) {
      executable = 'open';
      args = [file.path];
    } else if (Platform.isWindows) {
      executable = 'cmd';
      args = ['/c', 'start', '', file.path];
    } else {
      executable = 'xdg-open';
      args = [file.path];
    }
    try {
      final result = await _opener(executable, args);
      final output = '${result.stdout}${result.stderr}'.trim();
      return UpdateApplyResult(launched: result.exitCode == 0, output: output);
    } on Object catch (error) {
      throw HostException(
        PortErrorCode.internal,
        '无法打开更新文件：${formatPortErrorMessage(error)}',
      );
    }
  }

  bool _isNewerVersion(String candidate, String current) {
    List<int> parts(String value) => value
        .split(RegExp(r'[.+-]'))
        .map((part) => int.tryParse(part) ?? 0)
        .toList(growable: false);
    final a = parts(candidate);
    final b = parts(current);
    final length = a.length > b.length ? a.length : b.length;
    for (var index = 0; index < length; index++) {
      final left = index < a.length ? a[index] : 0;
      final right = index < b.length ? b[index] : 0;
      if (left != right) return left > right;
    }
    return false;
  }

  int _nowMillis() => DateTime.now().millisecondsSinceEpoch;

  Future<RemoteHost> _ensureRemote() async {
    final existing = _remote;
    if (existing != null) {
      if (!existing.running) await existing.start();
      return existing;
    }
    final relayUrl = _relayUrl;
    final host = RemoteHost(
      rpc: _remoteDispatch,
      bindAddress: _remoteBindAddress,
      port: _remotePort,
      relay: relayUrl == null || relayUrl.isEmpty
          ? null
          : RemoteRelayConfig.fromUrl(relayUrl, token: _relayToken ?? ''),
    );
    if (host.relay == null) await host.start();
    _remote = host;
    return host;
  }

  static const Set<String> _remoteAllowedMethods = {
    HostMethods.sessionsList,
    HostMethods.sessionsOpen,
    HostMethods.sessionsSnapshot,
    HostMethods.sessionsPrompt,
    HostMethods.sessionsCancel,
    HostMethods.permissionsRespond,
  };

  Future<Object?> _remoteDispatch(String method, JsonMap params) {
    if (!_remoteAllowedMethods.contains(method)) {
      throw HostException(PortErrorCode.unknownMethod, '远程端不允许调用：$method');
    }
    return _dispatch(method, params);
  }

  Future<Object?> _dispatch(String method, JsonMap params) async {
    switch (method) {
      case HostMethods.agentsList:
        return _agentHost.listAgents().map((agent) => agent.toJson()).toList();
      case HostMethods.sessionsList:
        final parsed = SessionsListParams.fromJson(params);
        return _agentHost
            .listSessions(
              projectPath: parsed.projectPath,
              excludeArchived: parsed.excludeArchived ?? false,
            )
            .map((summary) => summary.toJson())
            .toList();
      case HostMethods.sessionsCreate:
        final summary = await _agentHost.createSession(
          SessionsCreateParams.fromJson(params),
        );
        return summary.toJson();
      case HostMethods.sessionsFork:
        final summary = await _agentHost.forkSession(
          SessionsForkParams.fromJson(params),
        );
        return summary.toJson();
      case HostMethods.sessionsHandoff:
        final summary = await _agentHost.handoffSession(
          SessionsHandoffParams.fromJson(params),
        );
        return summary.toJson();
      case HostMethods.sessionsOpen:
        return _agentHost
            .openSession(SessionIdParams.fromJson(params).sessionId)
            .toJson();
      case HostMethods.sessionsSnapshot:
        final parsed = SessionsSnapshotParams.fromJson(params);
        return _agentHost
            .snapshot(parsed.sessionId, from: parsed.from)
            .toJson();
      case HostMethods.sessionsWatch:
        _agentHost.watch(SessionIdParams.fromJson(params).sessionId);
        return null;
      case HostMethods.sessionsUnwatch:
        _agentHost.unwatch(SessionIdParams.fromJson(params).sessionId);
        return null;
      case HostMethods.sessionsPrompt:
        final parsed = SessionsPromptParams.fromJson(params);
        await _agentHost.prompt(parsed.sessionId, parsed.content);
        return null;
      case HostMethods.sessionsCancel:
        _agentHost.cancel(SessionIdParams.fromJson(params).sessionId);
        return null;
      case HostMethods.permissionsRespond:
        await _agentHost.respondPermission(
          PermissionsRespondParams.fromJson(params),
        );
        return null;
      case HostMethods.sessionsSideQuestion:
        final result = await _agentHost.sideQuestion(
          SideQuestionParams.fromJson(params),
        );
        return result.toJson();
      case HostMethods.filesList:
        final files = await _agentHost.listFiles(
          FilesListParams.fromJson(params),
        );
        return files.map((file) => file.toJson()).toList();
      case HostMethods.filesRead:
        final file = await _agentHost.readFile(
          FilesReadParams.fromJson(params),
        );
        return file.toJson();
      case HostMethods.filesWrite:
        await _agentHost.writeFile(FilesWriteParams.fromJson(params));
        return null;
      case HostMethods.filesSearch:
        final matches = await _agentHost.searchFiles(
          FilesSearchParams.fromJson(params),
        );
        return matches.map((match) => match.toJson()).toList();
      case HostMethods.gitStatus:
        final status = await _agentHost.gitStatus(
          GitStatusParams.fromJson(params),
        );
        return status.toJson();
      case HostMethods.gitDiff:
        final diff = await _agentHost.gitDiff(GitDiffParams.fromJson(params));
        return diff.toJson();
      case HostMethods.gitPr:
        final pr = await _agentHost.pullRequest(
          GitPullRequestParams.fromJson(params),
        );
        return pr?.toJson();
      case HostMethods.terminalRun:
        final result = await _agentHost.runTerminal(
          TerminalRunParams.fromJson(params),
        );
        return result.toJson();
      case HostMethods.routinesList:
        return _routines
            .list()
            .map((Routine routine) => routine.toJson())
            .toList();
      case HostMethods.routinesCreate:
        final routine = await _routines.create(
          RoutineCreateParams.fromJson(params),
        );
        return routine.toJson();
      case HostMethods.routinesUpdate:
        final routine = await _routines.update(
          RoutineUpdateParams.fromJson(params),
        );
        return routine.toJson();
      case HostMethods.routinesDelete:
        await _routines.delete(RoutineIdParams.fromJson(params).id);
        return null;
      case HostMethods.routinesRun:
        final summary = await _routines.runNow(
          RoutineIdParams.fromJson(params).id,
        );
        return summary.toJson();
      case HostMethods.workflowsList:
        return _workflows
            .listDefinitions()
            .map((definition) => definition.toJson())
            .toList();
      case HostMethods.workflowsCreate:
        final definition = await _workflows.create(
          WorkflowCreateParams.fromJson(params),
        );
        return definition.toJson();
      case HostMethods.workflowsUpdate:
        final definition = await _workflows.update(
          WorkflowUpdateParams.fromJson(params),
        );
        return definition.toJson();
      case HostMethods.workflowsDelete:
        await _workflows.delete(WorkflowIdParams.fromJson(params).id);
        return null;
      case HostMethods.workflowsRunsList:
        return _workflows.listRuns().map((run) => run.toJson()).toList();
      case HostMethods.workflowsRun:
        final run = await _workflows.runWorkflow(
          WorkflowRunParams.fromJson(params).workflowId,
        );
        return run.toJson();
      case HostMethods.artifactsList:
        return _artifacts.list().map((artifact) => artifact.toJson()).toList();
      case HostMethods.artifactsCreate:
        final artifact = await _artifacts.create(
          ArtifactCreateParams.fromJson(params),
        );
        return artifact.toJson();
      case HostMethods.artifactsGet:
        return _artifacts.get(ArtifactIdParams.fromJson(params).id).toJson();
      case HostMethods.artifactsUpdate:
        final artifact = await _artifacts.update(
          ArtifactUpdateParams.fromJson(params),
        );
        return artifact.toJson();
      case HostMethods.artifactsRevert:
        final artifact = await _artifacts.revert(
          ArtifactRevertParams.fromJson(params),
        );
        return artifact.toJson();
      case HostMethods.artifactsDelete:
        await _artifacts.delete(ArtifactIdParams.fromJson(params).id);
        return null;
      case HostMethods.artifactsCommentsList:
        final comments = _artifacts.comments(
          ArtifactCommentsListParams.fromJson(params).artifactId,
        );
        return comments.map((comment) => comment.toJson()).toList();
      case HostMethods.artifactsCommentsAdd:
        final comment = await _artifacts.addComment(
          ArtifactCommentAddParams.fromJson(params),
        );
        return comment.toJson();
      case HostMethods.artifactsCommentsResolve:
        final comment = await _artifacts.resolveComment(
          ArtifactCommentResolveParams.fromJson(params),
        );
        return comment.toJson();
      case HostMethods.artifactsExport:
        final result = await _artifacts.export(
          ArtifactExportParams.fromJson(params),
        );
        return result.toJson();
      case HostMethods.artifactsPublish:
        final result = await _artifacts.publish(
          ArtifactPublishParams.fromJson(params),
        );
        return ArtifactPublishResult(
          url: 'http://$_host:${_http.port}${result.url}',
          version: result.version,
          publishedAt: result.publishedAt,
        ).toJson();
      case HostMethods.artifactsUnpublish:
        await _artifacts.unpublish(ArtifactIdParams.fromJson(params).id);
        return null;
      case HostMethods.pluginsList:
        return _extensions
            .listPlugins()
            .map((plugin) => plugin.toJson())
            .toList();
      case HostMethods.pluginsInstall:
        final plugin = await _extensions.installPlugin(
          PluginInstallParams.fromJson(params),
        );
        return plugin.toJson();
      case HostMethods.pluginsSetEnabled:
        final plugin = await _extensions.setPluginEnabled(
          PluginSetEnabledParams.fromJson(params),
        );
        return plugin.toJson();
      case HostMethods.pluginsUninstall:
        await _extensions.uninstallPlugin(
          ExtensionIdParams.fromJson(params).id,
        );
        return null;
      case HostMethods.skillsList:
        return _extensions.listSkills().map((skill) => skill.toJson()).toList();
      case HostMethods.skillsCreate:
        final skill = await _extensions.createSkill(
          SkillCreateParams.fromJson(params),
        );
        return skill.toJson();
      case HostMethods.skillsUpdate:
        final skill = await _extensions.updateSkill(
          SkillUpdateParams.fromJson(params),
        );
        return skill.toJson();
      case HostMethods.skillsDelete:
        await _extensions.deleteSkill(ExtensionIdParams.fromJson(params).id);
        return null;
      case HostMethods.mcpList:
        return _extensions
            .listMcpServers()
            .map((server) => server.toJson())
            .toList();
      case HostMethods.mcpCreate:
        final server = await _extensions.createMcpServer(
          McpServerCreateParams.fromJson(params),
        );
        return server.toJson();
      case HostMethods.mcpUpdate:
        final server = await _extensions.updateMcpServer(
          McpServerUpdateParams.fromJson(params),
        );
        return server.toJson();
      case HostMethods.mcpDelete:
        await _extensions.deleteMcpServer(
          ExtensionIdParams.fromJson(params).id,
        );
        return null;
      case HostMethods.botsList:
        return _extensions.listBots().map((bot) => bot.toJson()).toList();
      case HostMethods.botsCreate:
        final bot = await _extensions.createBot(
          BotCreateParams.fromJson(params),
        );
        return bot.toJson();
      case HostMethods.botsUpdate:
        final bot = await _extensions.updateBot(
          BotUpdateParams.fromJson(params),
        );
        return bot.toJson();
      case HostMethods.botsDelete:
        await _extensions.deleteBot(ExtensionIdParams.fromJson(params).id);
        return null;
      case HostMethods.marketplaceList:
        return _extensions
            .listMarketplace()
            .map((item) => item.toJson())
            .toList();
      case HostMethods.marketplaceInstall:
        final result = await _extensions.installMarketplaceItem(
          MarketplaceInstallParams.fromJson(params),
        );
        return result.toJson();
      case HostMethods.toolsList:
        return [
          const BuiltinToolInfo(
            id: 'browser',
            name: '内置浏览器',
            description: '打开 http/https 页面、提取正文与链接并点击链接。',
            available: true,
          ).toJson(),
          const BuiltinToolInfo(
            id: 'devices',
            name: '设备控制',
            description: '列出并操作 Android / iOS 模拟器设备。',
            available: true,
          ).toJson(),
          BuiltinToolInfo(
            id: 'computer',
            name: 'Computer use',
            description: '截取桌面屏幕截图。',
            available: _computerTools.available,
          ).toJson(),
          const BuiltinToolInfo(
            id: 'remote-desktop',
            name: 'Remote Desktop',
            description: '通过远程通道访问其他计算机（随 M8 远程能力提供）。',
            available: false,
          ).toJson(),
        ];
      case HostMethods.browserNavigate:
        return _browser
            .navigate(BrowserNavigateParams.fromJson(params).url)
            .then((page) => page.toJson());
      case HostMethods.browserClick:
        return _browser
            .click(BrowserClickParams.fromJson(params).target)
            .then((page) => page.toJson());
      case HostMethods.browserBack:
        return _browser.back().toJson();
      case HostMethods.browserSnapshot:
        return _browser.snapshot().toJson();
      case HostMethods.devicesList:
        return _deviceTools.listDevices().then(
          (devices) => devices.map((device) => device.toJson()).toList(),
        );
      case HostMethods.computerScreenshot:
        return _computerTools.screenshot().then(
          (path) => ComputerScreenshotResult(path: path).toJson(),
        );
      case HostMethods.remoteCreatePairing:
        final host = await _ensureRemote();
        final pairing = await host.createPairing();
        return pairing.toOffer().toJson();
      case HostMethods.remoteCancelPairing:
        _remote?.cancelPairing();
        return null;
      case HostMethods.remoteStatus:
        var host = _remote;
        if (host == null && _relayUrl != null && _relayUrl!.isNotEmpty) {
          host = await _ensureRemote();
        }
        if (host == null || !host.running) {
          return const RemoteStatus(
            running: false,
            url: null,
            pairedConnections: 0,
            pairing: null,
          ).toJson();
        }
        return RemoteStatus(
          running: true,
          url: host.baseUrl,
          pairedConnections: host.pairedConnections,
          pairing: host.currentPairing?.toOffer(),
          relayUrl: host.relay?.clientBaseUrl,
        ).toJson();
      case HostMethods.remoteConfigure:
        final parsed = RemoteConfigureParams.fromJson(params);
        await _remote?.close();
        _remote = null;
        final relayUrl = parsed.relayUrl?.trim();
        _relayUrl = relayUrl == null || relayUrl.isEmpty ? null : relayUrl;
        final relayToken = parsed.relayToken?.trim();
        _relayToken = relayToken == null || relayToken.isEmpty
            ? null
            : relayToken;
        if (_relayUrl != null) {
          final host = await _ensureRemote();
          return RemoteStatus(
            running: true,
            url: host.baseUrl,
            pairedConnections: host.pairedConnections,
            pairing: host.currentPairing?.toOffer(),
            relayUrl: host.relay?.clientBaseUrl,
          ).toJson();
        }
        return const RemoteStatus(
          running: false,
          url: null,
          pairedConnections: 0,
          pairing: null,
        ).toJson();
      case HostMethods.sshTargetsList:
        return _sshTargets.list().map((target) => target.toJson()).toList();
      case HostMethods.sshTargetsCreate:
        final target = await _sshTargets.create(
          SshTargetCreateParams.fromJson(params),
        );
        return target.toJson();
      case HostMethods.sshTargetsDelete:
        await _sshTargets.delete(SshTargetIdParams.fromJson(params).id);
        return null;
      case HostMethods.sshTargetsTest:
        final result = await _sshTargets.test(
          SshTargetIdParams.fromJson(params).id,
        );
        return result.toJson();
      case HostMethods.sshTunnelOpen:
        final result = await _sshTargets.openTunnel(
          SshTargetIdParams.fromJson(params).id,
        );
        return result.toJson();
      case HostMethods.sshTunnelClose:
        final result = await _sshTargets.closeTunnel(
          SshTargetIdParams.fromJson(params).id,
        );
        return result.toJson();
      case HostMethods.sshDeploy:
        final result = await _sshTargets.deploy(
          SshTargetIdParams.fromJson(params).id,
        );
        return result.toJson();
      case HostMethods.reportsCreate:
        return (await _createReport(ProblemReportCreateParams.fromJson(params)))
            .toJson();
      case HostMethods.updateCheck:
        return (await _checkUpdate()).toJson();
      case HostMethods.updateDownload:
        return (await _downloadUpdate(UpdateDownloadParams.fromJson(params)))
            .toJson();
      case HostMethods.updateApply:
        return (await _applyUpdate(UpdateApplyParams.fromJson(params)))
            .toJson();
      case HostMethods.usageSummary:
        return _agentHost.usageSummary().toJson();
      case HostMethods.workflowsApprove:
        final parsed = WorkflowApproveParams.fromJson(params);
        final run = await _workflows.approve(
          parsed.runId,
          approved: parsed.approved,
        );
        return run.toJson();
      default:
        throw HostException(
          PortErrorCode.unknownMethod,
          'Unknown method: $method',
        );
    }
  }

  void _broadcast(HostEvent event) {
    _remote?.publishEvent(event.toJson());
    final message = PortEvent(event: event.toJson());
    for (final socket in _sockets.toList(growable: false)) {
      _send(socket, message);
    }
  }

  void _send(WebSocket socket, FromPortMessage message) {
    if (socket.readyState != WebSocket.open) return;
    try {
      socket.add(jsonEncode(message.toJson()));
    } on Object {
      // 连接刚断开，忽略写入失败。
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _browser.dispose();
    _sshTargets.closeAll();
    await _remote?.close();
    await _routines.close();
    await _workflows.close();
    await _workflowSubscription.cancel();
    await _eventsSubscription.cancel();
    for (final socket in _sockets.toList(growable: false)) {
      try {
        await socket.close();
      } on Object {
        // 已关闭。
      }
    }
    _sockets.clear();
    await _httpSubscription.cancel();
    await _http.close(force: true);
    if (_ownsHost) await _agentHost.close();
  }
}

/// 生成本地 daemon 的随机 token。
String generateDaemonToken() {
  final random = Random.secure();
  final bytes = List<int>.generate(24, (_) => random.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

AgentHost _createDefaultHost(ExtensionRegistry registry) {
  final script = _findNativeMcpScript();
  return AgentHost(
    instructionsProvider: registry.promptInstructions,
    environmentProvider: registry.agentEnvironment,
    drivers: script == null
        ? null
        : {'claude-code': ClaudeDriver(mcpToolScript: script)},
  );
}

String? _findNativeMcpScript() {
  final starts = <Directory>[
    Directory.current,
    File(Platform.script.toFilePath()).parent,
  ];
  for (final start in starts) {
    var dir = start;
    for (var depth = 0; depth < 8; depth++) {
      final candidate = File(
        '${dir.path}${Platform.pathSeparator}packages'
        '${Platform.pathSeparator}daemon${Platform.pathSeparator}bin'
        '${Platform.pathSeparator}athena_mcp.dart',
      );
      if (candidate.existsSync()) return candidate.path;
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }
  }
  return null;
}

Future<ProcessResult> _defaultOpener(String executable, List<String> args) =>
    Process.run(executable, args);
