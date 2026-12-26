/// 支持与问题报告契约。
library;

import 'json.dart';

/// `reports.create` 参数：把一份问题报告保存到 daemon 数据目录。
class ProblemReportCreateParams {
  const ProblemReportCreateParams({
    required this.title,
    required this.details,
    this.context = const {},
  });

  factory ProblemReportCreateParams.fromJson(JsonMap json) =>
      ProblemReportCreateParams(
        title: jsonString(json, 'title'),
        details: jsonString(json, 'details'),
        context: _contextFromJson(json),
      );

  final String title;
  final String details;

  /// 附加的环境信息（版本、平台等）。
  final Map<String, String> context;

  JsonMap toJson() => {
    'title': title,
    'details': details,
    if (context.isNotEmpty) 'context': context,
  };
}

Map<String, String> _contextFromJson(JsonMap json) {
  final raw = jsonMapOrNull(json, 'context');
  if (raw == null) return const {};
  return {
    for (final entry in raw.entries)
      if (entry.value != null) entry.key: '${entry.value}',
  };
}

/// `reports.create` 结果。
class ProblemReportResult {
  const ProblemReportResult({
    required this.id,
    required this.path,
    required this.createdAt,
  });

  factory ProblemReportResult.fromJson(JsonMap json) => ProblemReportResult(
    id: jsonString(json, 'id'),
    path: jsonString(json, 'path'),
    createdAt: jsonInt(json, 'createdAt'),
  );

  final String id;
  final String path;
  final int createdAt;

  JsonMap toJson() => {'id': id, 'path': path, 'createdAt': createdAt};
}

/// `update.check` 结果：对比当前版本与更新源中的最新版本。
class UpdateStatus {
  const UpdateStatus({
    required this.currentVersion,
    required this.latestVersion,
    required this.available,
    required this.notes,
    required this.url,
    required this.error,
  });

  factory UpdateStatus.fromJson(JsonMap json) => UpdateStatus(
    currentVersion: jsonString(json, 'currentVersion'),
    latestVersion: jsonStringOrNull(json, 'latestVersion'),
    available: json['available'] == true,
    notes: jsonStringOrNull(json, 'notes'),
    url: jsonStringOrNull(json, 'url'),
    error: jsonStringOrNull(json, 'error'),
  );

  final String currentVersion;
  final String? latestVersion;
  final bool available;
  final String? notes;
  final String? url;
  final String? error;

  JsonMap toJson() => {
    'currentVersion': currentVersion,
    ...withOptional({}, 'latestVersion', latestVersion),
    'available': available,
    ...withOptional({}, 'notes', notes),
    ...withOptional({}, 'url', url),
    ...withOptional({}, 'error', error),
  };
}

/// `update.download` 参数：把更新地址下载到本地更新目录。
class UpdateDownloadParams {
  const UpdateDownloadParams({required this.url, this.fileName});

  factory UpdateDownloadParams.fromJson(JsonMap json) => UpdateDownloadParams(
    url: jsonString(json, 'url'),
    fileName: jsonStringOrNull(json, 'fileName'),
  );

  final String url;
  final String? fileName;

  JsonMap toJson() => {'url': url, ...withOptional({}, 'fileName', fileName)};
}

/// `update.download` 结果。
class UpdateDownloadResult {
  const UpdateDownloadResult({required this.path, required this.sizeBytes});

  factory UpdateDownloadResult.fromJson(JsonMap json) => UpdateDownloadResult(
    path: jsonString(json, 'path'),
    sizeBytes: jsonInt(json, 'sizeBytes'),
  );

  final String path;
  final int sizeBytes;

  JsonMap toJson() => {'path': path, 'sizeBytes': sizeBytes};
}

/// `update.apply` 参数：用系统默认方式打开已下载的更新文件。
class UpdateApplyParams {
  const UpdateApplyParams({required this.path});

  factory UpdateApplyParams.fromJson(JsonMap json) =>
      UpdateApplyParams(path: jsonString(json, 'path'));

  final String path;

  JsonMap toJson() => {'path': path};
}

/// `update.apply` 结果。
class UpdateApplyResult {
  const UpdateApplyResult({required this.launched, required this.output});

  factory UpdateApplyResult.fromJson(JsonMap json) => UpdateApplyResult(
    launched: json['launched'] == true,
    output: jsonStringOrNull(json, 'output') ?? '',
  );

  final bool launched;
  final String output;

  JsonMap toJson() => {'launched': launched, 'output': output};
}
