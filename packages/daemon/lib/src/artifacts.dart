import 'dart:convert';
import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';

import 'discovery.dart';
import 'exporters.dart';

/// Artifacts 存储：版本化制品、评论、导出与发布。
class ArtifactStore {
  ArtifactStore({
    String? storePath,
    String? exportDir,
    String? publishedDir,
    int Function()? now,
  }) : storePath =
           storePath ??
           '${athenaHome()}${Platform.pathSeparator}artifacts.json',
       exportDir =
           exportDir ?? '${athenaHome()}${Platform.pathSeparator}exports',
       publishedDir =
           publishedDir ?? '${athenaHome()}${Platform.pathSeparator}published',
       _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final String storePath;
  final String exportDir;
  final String publishedDir;
  final int Function() _now;
  final Map<String, Artifact> _artifacts = {};
  final Map<String, ArtifactComment> _comments = {};
  int _sequence = 0;

  List<Artifact> list() {
    final items = _artifacts.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return items;
  }

  Future<void> load() async {
    _artifacts.clear();
    _comments.clear();
    final file = File(storePath);
    if (!await file.exists()) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      final map = jsonValueMap(decoded, 'artifacts.json');
      for (final item in jsonListOrNull(map, 'artifacts') ?? const []) {
        final artifact = Artifact.fromJson(
          jsonValueMap(item, r'$.artifacts[]'),
        );
        _artifacts[artifact.id] = artifact;
      }
      for (final item in jsonListOrNull(map, 'comments') ?? const []) {
        final comment = ArtifactComment.fromJson(
          jsonValueMap(item, r'$.comments[]'),
        );
        _comments[comment.id] = comment;
      }
    } on Object {
      // 文件损坏时按空存储处理。
    }
  }

  Artifact get(String id) => _requireArtifact(id);

  Future<Artifact> create(ArtifactCreateParams params) async {
    final title = params.title.trim();
    if (title.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '制品标题不能为空');
    }
    final now = _now();
    final id = 'a-${now.toRadixString(36)}-${++_sequence}';
    final artifact = Artifact(
      id: id,
      title: title,
      kind: params.kind,
      currentVersion: 1,
      versions: [
        ArtifactVersion(
          version: 1,
          content: params.content,
          note: params.note?.trim().isEmpty ?? true
              ? null
              : params.note!.trim(),
          createdAt: now,
        ),
      ],
      createdAt: now,
      updatedAt: now,
      publishedVersion: null,
      publishedAt: null,
    );
    _artifacts[id] = artifact;
    await _persist();
    return artifact;
  }

  Future<Artifact> update(ArtifactUpdateParams params) async {
    final existing = _requireArtifact(params.id);
    final title = params.title?.trim();
    if (title != null && title.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '制品标题不能为空');
    }
    final now = _now();
    final version = existing.currentVersion + 1;
    final note = params.note?.trim();
    final updated = existing.copyWith(
      title: title,
      currentVersion: version,
      versions: [
        ...existing.versions,
        ArtifactVersion(
          version: version,
          content: params.content,
          note: note == null || note.isEmpty ? null : note,
          createdAt: now,
        ),
      ],
      updatedAt: now,
    );
    _artifacts[updated.id] = updated;
    await _persist();
    return updated;
  }

  Future<Artifact> revert(ArtifactRevertParams params) async {
    final existing = _requireArtifact(params.id);
    ArtifactVersion? target;
    for (final version in existing.versions) {
      if (version.version == params.version) {
        target = version;
        break;
      }
    }
    if (target == null) {
      throw HostException(
        PortErrorCode.notFound,
        'No such artifact version: ${params.version}',
      );
    }
    final now = _now();
    final version = existing.currentVersion + 1;
    final updated = existing.copyWith(
      currentVersion: version,
      versions: [
        ...existing.versions,
        ArtifactVersion(
          version: version,
          content: Map<String, Object?>.of(target.content),
          note: '还原到版本 ${target.version}',
          createdAt: now,
        ),
      ],
      updatedAt: now,
    );
    _artifacts[updated.id] = updated;
    await _persist();
    return updated;
  }

  Future<void> delete(String id) async {
    _requireArtifact(id);
    _artifacts.remove(id);
    _comments.removeWhere((_, comment) => comment.artifactId == id);
    await _persist();
  }

  List<ArtifactComment> comments(String artifactId) {
    _requireArtifact(artifactId);
    final items =
        _comments.values
            .where((comment) => comment.artifactId == artifactId)
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return items;
  }

  Future<ArtifactComment> addComment(ArtifactCommentAddParams params) async {
    final artifact = _requireArtifact(params.artifactId);
    final anchor = params.anchor.trim();
    final text = params.text.trim();
    if (anchor.isEmpty || text.isEmpty) {
      throw const HostException(PortErrorCode.invalidParams, '评论需要锚点与内容');
    }
    final version = params.version ?? artifact.currentVersion;
    final now = _now();
    final comment = ArtifactComment(
      id: 'c-${now.toRadixString(36)}-${++_sequence}',
      artifactId: artifact.id,
      version: version,
      anchor: anchor,
      text: text,
      resolved: false,
      createdAt: now,
    );
    _comments[comment.id] = comment;
    await _persist();
    return comment;
  }

  Future<ArtifactComment> resolveComment(
    ArtifactCommentResolveParams params,
  ) async {
    _requireArtifact(params.artifactId);
    final comment = _comments[params.commentId];
    if (comment == null || comment.artifactId != params.artifactId) {
      throw HostException(
        PortErrorCode.notFound,
        'No such comment: ${params.commentId}',
      );
    }
    final updated = comment.copyWith(resolved: true);
    _comments[comment.id] = updated;
    await _persist();
    return updated;
  }

  /// 导出一个版本为文件（pptx / docx / html）。
  Future<ArtifactExportResult> export(ArtifactExportParams params) async {
    final artifact = _requireArtifact(params.id);
    final version = _findVersion(
      artifact,
      params.version ?? artifact.currentVersion,
    );
    final format = params.format.toLowerCase();
    final String extension;
    final List<int> bytes;
    switch (format) {
      case 'pptx':
        if (artifact.kind != ArtifactKind.slides) {
          throw const HostException(
            PortErrorCode.invalidParams,
            '只有幻灯片制品可以导出 PPTX',
          );
        }
        bytes = buildPptx(artifact.title, parseSlides(version.content));
        extension = 'pptx';
      case 'docx':
        if (artifact.kind != ArtifactKind.document) {
          throw const HostException(
            PortErrorCode.invalidParams,
            '只有文档制品可以导出 DOCX',
          );
        }
        final markdown = version.content['markdown'];
        bytes = buildDocx(artifact.title, markdown is String ? markdown : '');
        extension = 'docx';
      case 'html':
        bytes = utf8.encode(renderArtifactHtml(artifact, version));
        extension = 'html';
      default:
        throw HostException(
          PortErrorCode.invalidParams,
          '不支持的导出格式：${params.format}',
        );
    }
    final directory = Directory(exportDir);
    await directory.create(recursive: true);
    final fileName =
        '${_sanitizeFileName(artifact.title)}-v${version.version}.$extension';
    final file = File('${directory.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return ArtifactExportResult(
      format: format,
      fileName: fileName,
      path: file.path,
      sizeBytes: bytes.length,
    );
  }

  /// 发布一个版本的静态 HTML，返回相对访问路径 `/p/<id>`（daemon 会补全主机与端口）。
  Future<ArtifactPublishResult> publish(ArtifactPublishParams params) async {
    final artifact = _requireArtifact(params.id);
    final version = _findVersion(
      artifact,
      params.version ?? artifact.currentVersion,
    );
    final directory = Directory(publishedDir);
    await directory.create(recursive: true);
    final file = File(
      '${directory.path}${Platform.pathSeparator}${artifact.id}.html',
    );
    await file.writeAsString(
      renderArtifactHtml(artifact, version),
      flush: true,
    );
    final now = _now();
    _artifacts[artifact.id] = artifact.copyWith(
      publishedVersion: version.version,
      publishedAt: now,
    );
    await _persist();
    return ArtifactPublishResult(
      url: '/p/${artifact.id}',
      version: version.version,
      publishedAt: now,
    );
  }

  /// 取消发布并删除静态文件。
  Future<void> unpublish(String id) async {
    final artifact = _requireArtifact(id);
    final file = File(
      '$publishedDir${Platform.pathSeparator}${artifact.id}.html',
    );
    if (await file.exists()) await file.delete();
    _artifacts[id] = artifact.copyWith(clearPublished: true);
    await _persist();
  }

  /// 读取已发布页面的 HTML；不存在或 id 非法时为 null。
  Future<String?> publishedHtml(String publishId) async {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(publishId)) return null;
    final file = File('$publishedDir${Platform.pathSeparator}$publishId.html');
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  ArtifactVersion _findVersion(Artifact artifact, int version) {
    for (final item in artifact.versions) {
      if (item.version == version) return item;
    }
    throw HostException(
      PortErrorCode.notFound,
      'No such artifact version: $version',
    );
  }

  String _sanitizeFileName(String value) {
    final cleaned = value.trim().replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '-');
    final trimmed = cleaned.replaceAll(RegExp(r'^-+|-+$'), '');
    return trimmed.isEmpty ? 'artifact' : trimmed;
  }

  Artifact _requireArtifact(String id) {
    final artifact = _artifacts[id];
    if (artifact == null) {
      throw HostException(PortErrorCode.notFound, 'No such artifact: $id');
    }
    return artifact;
  }

  Future<void> _persist() async {
    final file = File(storePath);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp-$pid');
    final comments = _comments.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    await temporary.writeAsString(
      jsonEncode({
        'artifacts': list().map((artifact) => artifact.toJson()).toList(),
        'comments': comments.map((comment) => comment.toJson()).toList(),
      }),
    );
    await temporary.rename(file.path);
  }
}
