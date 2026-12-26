/// Artifacts 契约：版本化网页、文档、幻灯片与画布，以及评论、导出与发布。
library;

import 'json.dart';

/// 制品类型。
enum ArtifactKind {
  document('document'),
  web('web'),
  slides('slides'),
  canvas('canvas');

  const ArtifactKind(this.wireName);

  final String wireName;

  static ArtifactKind fromWire(String value) => switch (value) {
    'document' => document,
    'web' => web,
    'slides' => slides,
    'canvas' => canvas,
    _ => throw FormatException('Unknown artifact kind: $value'),
  };
}

/// 制品的一个版本。
class ArtifactVersion {
  const ArtifactVersion({
    required this.version,
    required this.content,
    required this.note,
    required this.createdAt,
  });

  factory ArtifactVersion.fromJson(JsonMap json) => ArtifactVersion(
    version: jsonInt(json, 'version'),
    content: jsonMap(json, 'content'),
    note: jsonStringOrNull(json, 'note'),
    createdAt: jsonInt(json, 'createdAt'),
  );

  final int version;

  /// 按类型约定的内容：document `{markdown}`、web `{html}`、
  /// slides `{slides: [{title, bullets, notes?}]}`、canvas `{svg}`。
  final JsonMap content;
  final String? note;
  final int createdAt;

  JsonMap toJson() => {
    'version': version,
    'content': content,
    ...withOptional({}, 'note', note),
    'createdAt': createdAt,
  };
}

/// 一个制品及其版本历史。
class Artifact {
  const Artifact({
    required this.id,
    required this.title,
    required this.kind,
    required this.currentVersion,
    required this.versions,
    required this.createdAt,
    required this.updatedAt,
    required this.publishedVersion,
    required this.publishedAt,
  });

  factory Artifact.fromJson(JsonMap json) => Artifact(
    id: jsonString(json, 'id'),
    title: jsonString(json, 'title'),
    kind: ArtifactKind.fromWire(jsonString(json, 'kind')),
    currentVersion: jsonInt(json, 'currentVersion'),
    versions: [
      for (final item in jsonList(json, 'versions'))
        ArtifactVersion.fromJson(jsonValueMap(item, r'$.versions[]')),
    ],
    createdAt: jsonInt(json, 'createdAt'),
    updatedAt: jsonInt(json, 'updatedAt'),
    publishedVersion: jsonIntOrNull(json, 'publishedVersion'),
    publishedAt: jsonIntOrNull(json, 'publishedAt'),
  );

  final String id;
  final String title;
  final ArtifactKind kind;
  final int currentVersion;
  final List<ArtifactVersion> versions;
  final int createdAt;
  final int updatedAt;
  final int? publishedVersion;
  final int? publishedAt;

  ArtifactVersion get current =>
      versions.firstWhere((item) => item.version == currentVersion);

  bool get published =>
      publishedVersion != null && publishedVersion == currentVersion;

  Artifact copyWith({
    String? title,
    int? currentVersion,
    List<ArtifactVersion>? versions,
    int? updatedAt,
    int? publishedVersion,
    int? publishedAt,
    bool clearPublished = false,
  }) => Artifact(
    id: id,
    title: title ?? this.title,
    kind: kind,
    currentVersion: currentVersion ?? this.currentVersion,
    versions: versions ?? this.versions,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    publishedVersion: clearPublished
        ? null
        : (publishedVersion ?? this.publishedVersion),
    publishedAt: clearPublished ? null : (publishedAt ?? this.publishedAt),
  );

  JsonMap toJson() => {
    'id': id,
    'title': title,
    'kind': kind.wireName,
    'currentVersion': currentVersion,
    'versions': versions.map((version) => version.toJson()).toList(),
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    ...withOptional({}, 'publishedVersion', publishedVersion),
    ...withOptional({}, 'publishedAt', publishedAt),
  };
}

/// 制品上的一条评论；`anchor` 指向具体位置（如 `slide-2` 或 `overall`）。
class ArtifactComment {
  const ArtifactComment({
    required this.id,
    required this.artifactId,
    required this.version,
    required this.anchor,
    required this.text,
    required this.resolved,
    required this.createdAt,
  });

  factory ArtifactComment.fromJson(JsonMap json) => ArtifactComment(
    id: jsonString(json, 'id'),
    artifactId: jsonString(json, 'artifactId'),
    version: jsonInt(json, 'version'),
    anchor: jsonString(json, 'anchor'),
    text: jsonString(json, 'text'),
    resolved: jsonBool(json, 'resolved'),
    createdAt: jsonInt(json, 'createdAt'),
  );

  final String id;
  final String artifactId;
  final int version;
  final String anchor;
  final String text;
  final bool resolved;
  final int createdAt;

  ArtifactComment copyWith({bool? resolved}) => ArtifactComment(
    id: id,
    artifactId: artifactId,
    version: version,
    anchor: anchor,
    text: text,
    resolved: resolved ?? this.resolved,
    createdAt: createdAt,
  );

  JsonMap toJson() => {
    'id': id,
    'artifactId': artifactId,
    'version': version,
    'anchor': anchor,
    'text': text,
    'resolved': resolved,
    'createdAt': createdAt,
  };
}

/// `artifacts.create` 参数。
class ArtifactCreateParams {
  const ArtifactCreateParams({
    required this.title,
    required this.kind,
    required this.content,
    this.note,
  });

  factory ArtifactCreateParams.fromJson(JsonMap json) => ArtifactCreateParams(
    title: jsonString(json, 'title'),
    kind: ArtifactKind.fromWire(jsonString(json, 'kind')),
    content: jsonMap(json, 'content'),
    note: jsonStringOrNull(json, 'note'),
  );

  final String title;
  final ArtifactKind kind;
  final JsonMap content;
  final String? note;

  JsonMap toJson() => {
    'title': title,
    'kind': kind.wireName,
    'content': content,
    ...withOptional({}, 'note', note),
  };
}

/// `artifacts.update` 参数：保存为新版本。
class ArtifactUpdateParams {
  const ArtifactUpdateParams({
    required this.id,
    this.title,
    required this.content,
    this.note,
  });

  factory ArtifactUpdateParams.fromJson(JsonMap json) => ArtifactUpdateParams(
    id: jsonString(json, 'id'),
    title: jsonStringOrNull(json, 'title'),
    content: jsonMap(json, 'content'),
    note: jsonStringOrNull(json, 'note'),
  );

  final String id;
  final String? title;
  final JsonMap content;
  final String? note;

  JsonMap toJson() => {
    'id': id,
    ...withOptional({}, 'title', title),
    'content': content,
    ...withOptional({}, 'note', note),
  };
}

/// `artifacts.revert` 参数：把指定版本的内容保存为新版本。
class ArtifactRevertParams {
  const ArtifactRevertParams({required this.id, required this.version});

  factory ArtifactRevertParams.fromJson(JsonMap json) => ArtifactRevertParams(
    id: jsonString(json, 'id'),
    version: jsonInt(json, 'version'),
  );

  final String id;
  final int version;

  JsonMap toJson() => {'id': id, 'version': version};
}

/// `artifacts.get` / `artifacts.delete` / `artifacts.unpublish` 参数。
class ArtifactIdParams {
  const ArtifactIdParams({required this.id});

  factory ArtifactIdParams.fromJson(JsonMap json) =>
      ArtifactIdParams(id: jsonString(json, 'id'));

  final String id;

  JsonMap toJson() => {'id': id};
}

/// `artifacts.comments.add` 参数。
class ArtifactCommentAddParams {
  const ArtifactCommentAddParams({
    required this.artifactId,
    this.version,
    required this.anchor,
    required this.text,
  });

  factory ArtifactCommentAddParams.fromJson(JsonMap json) =>
      ArtifactCommentAddParams(
        artifactId: jsonString(json, 'artifactId'),
        version: jsonIntOrNull(json, 'version'),
        anchor: jsonString(json, 'anchor'),
        text: jsonString(json, 'text'),
      );

  final String artifactId;
  final int? version;
  final String anchor;
  final String text;

  JsonMap toJson() => {
    'artifactId': artifactId,
    ...withOptional({}, 'version', version),
    'anchor': anchor,
    'text': text,
  };
}

/// `artifacts.comments.list` 参数。
class ArtifactCommentsListParams {
  const ArtifactCommentsListParams({required this.artifactId});

  factory ArtifactCommentsListParams.fromJson(JsonMap json) =>
      ArtifactCommentsListParams(artifactId: jsonString(json, 'artifactId'));

  final String artifactId;

  JsonMap toJson() => {'artifactId': artifactId};
}

/// `artifacts.comments.resolve` 参数。
class ArtifactCommentResolveParams {
  const ArtifactCommentResolveParams({
    required this.artifactId,
    required this.commentId,
  });

  factory ArtifactCommentResolveParams.fromJson(JsonMap json) =>
      ArtifactCommentResolveParams(
        artifactId: jsonString(json, 'artifactId'),
        commentId: jsonString(json, 'commentId'),
      );

  final String artifactId;
  final String commentId;

  JsonMap toJson() => {'artifactId': artifactId, 'commentId': commentId};
}

/// `artifacts.export` 参数。
class ArtifactExportParams {
  const ArtifactExportParams({
    required this.id,
    this.version,
    required this.format,
  });

  factory ArtifactExportParams.fromJson(JsonMap json) => ArtifactExportParams(
    id: jsonString(json, 'id'),
    version: jsonIntOrNull(json, 'version'),
    format: jsonString(json, 'format'),
  );

  final String id;
  final int? version;

  /// `pptx`（幻灯片）、`docx`（文档）、`html`（网页/幻灯片/文档）。
  final String format;

  JsonMap toJson() => {
    'id': id,
    ...withOptional({}, 'version', version),
    'format': format,
  };
}

/// `artifacts.export` 结果。
class ArtifactExportResult {
  const ArtifactExportResult({
    required this.format,
    required this.fileName,
    required this.path,
    required this.sizeBytes,
  });

  factory ArtifactExportResult.fromJson(JsonMap json) => ArtifactExportResult(
    format: jsonString(json, 'format'),
    fileName: jsonString(json, 'fileName'),
    path: jsonString(json, 'path'),
    sizeBytes: jsonInt(json, 'sizeBytes'),
  );

  final String format;
  final String fileName;
  final String path;
  final int sizeBytes;

  JsonMap toJson() => {
    'format': format,
    'fileName': fileName,
    'path': path,
    'sizeBytes': sizeBytes,
  };
}

/// `artifacts.publish` 参数。
class ArtifactPublishParams {
  const ArtifactPublishParams({required this.id, this.version});

  factory ArtifactPublishParams.fromJson(JsonMap json) => ArtifactPublishParams(
    id: jsonString(json, 'id'),
    version: jsonIntOrNull(json, 'version'),
  );

  final String id;
  final int? version;

  JsonMap toJson() => {'id': id, ...withOptional({}, 'version', version)};
}

/// `artifacts.publish` 结果。
class ArtifactPublishResult {
  const ArtifactPublishResult({
    required this.url,
    required this.version,
    required this.publishedAt,
  });

  factory ArtifactPublishResult.fromJson(JsonMap json) => ArtifactPublishResult(
    url: jsonString(json, 'url'),
    version: jsonInt(json, 'version'),
    publishedAt: jsonInt(json, 'publishedAt'),
  );

  final String url;
  final int version;
  final int publishedAt;

  JsonMap toJson() => {
    'url': url,
    'version': version,
    'publishedAt': publishedAt,
  };
}
