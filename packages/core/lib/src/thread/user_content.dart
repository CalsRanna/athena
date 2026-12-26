/// 用户输入及其引用内容（移植自 Kettu `src/shared/thread.ts`）。
library;

import '../protocol/json.dart';

/// 斜杠命令的来源（`CommandOrigin`）。
sealed class CommandOrigin {
  const CommandOrigin();

  factory CommandOrigin.fromJson(JsonMap json) {
    switch (json['kind']) {
      case 'plugin':
        return PluginCommandOrigin(
          id: jsonString(json, 'id'),
          name: jsonString(json, 'name'),
          title: jsonString(json, 'title'),
        );
      case 'user':
        return const UserCommandOrigin();
      default:
        throw FormatException('Unknown CommandOrigin kind: ${json['kind']}');
    }
  }

  JsonMap toJson();
}

/// 插件提供的命令。
final class PluginCommandOrigin extends CommandOrigin {
  const PluginCommandOrigin({
    required this.id,
    required this.name,
    required this.title,
  });

  final String id;
  final String name;
  final String title;

  @override
  JsonMap toJson() => {
    'kind': 'plugin',
    'id': id,
    'name': name,
    'title': title,
  };
}

/// 用户自定义命令。
final class UserCommandOrigin extends CommandOrigin {
  const UserCommandOrigin();

  @override
  JsonMap toJson() => const {'kind': 'user'};
}

/// Kettu 展开后的命令：消息实际发给 Agent 的文本。
class CommandRun {
  const CommandRun({
    required this.name,
    required this.origin,
    required this.sent,
  });

  factory CommandRun.fromJson(JsonMap json) => CommandRun(
    name: jsonString(json, 'name'),
    origin: CommandOrigin.fromJson(jsonMap(json, 'origin')),
    sent: jsonString(json, 'sent'),
  );

  final String name;
  final CommandOrigin origin;
  final String sent;

  JsonMap toJson() => {'name': name, 'origin': origin.toJson(), 'sent': sent};
}

/// 用户发出的一条内容：文本或引用。
sealed class UserContent {
  const UserContent();

  factory UserContent.fromJson(JsonMap json) {
    switch (json['type']) {
      case 'text':
        return TextUserContent(
          text: jsonString(json, 'text'),
          command: json['command'] == null
              ? null
              : CommandRun.fromJson(jsonMap(json, 'command')),
          asWritten: json['asWritten'] == true ? true : null,
        );
      case 'ref':
        return RefUserContent(ref: ContentRef.fromJson(jsonMap(json, 'ref')));
      default:
        throw FormatException('Unknown UserContent type: ${json['type']}');
    }
  }

  JsonMap toJson();
}

final class TextUserContent extends UserContent {
  const TextUserContent({required this.text, this.command, this.asWritten});

  final String text;
  final CommandRun? command;

  /// 插件改写文本后用户再次发送原文时置为 true。
  final bool? asWritten;

  @override
  JsonMap toJson() => {
    'type': 'text',
    'text': text,
    if (command != null) 'command': command!.toJson(),
    if (asWritten == true) 'asWritten': true,
  };
}

final class RefUserContent extends UserContent {
  const RefUserContent({required this.ref});

  final ContentRef ref;

  @override
  JsonMap toJson() => {'type': 'ref', 'ref': ref.toJson()};
}

/// 对话中引用的内容。
sealed class ContentRef {
  const ContentRef();

  factory ContentRef.fromJson(JsonMap json) {
    switch (json['kind']) {
      case 'image':
        final data = jsonStringOrNull(json, 'data');
        final blob = jsonStringOrNull(json, 'blob');
        if (data == null && blob == null) {
          throw const FormatException(
            'ContentRef(image): expected data or blob',
          );
        }
        return ImageContentRef(
          mimeType: jsonString(json, 'mimeType'),
          data: data,
          blob: blob,
        );
      case 'audio':
        return AudioContentRef(
          mimeType: jsonString(json, 'mimeType'),
          data: jsonString(json, 'data'),
          size: jsonInt(json, 'size'),
          name: jsonStringOrNull(json, 'name'),
        );
      case 'video':
        return VideoContentRef(
          mimeType: jsonString(json, 'mimeType'),
          data: jsonString(json, 'data'),
          size: jsonInt(json, 'size'),
          name: jsonStringOrNull(json, 'name'),
        );
      case 'link':
        return LinkContentRef(
          uri: jsonString(json, 'uri'),
          name: jsonString(json, 'name'),
        );
      case 'attachment':
        return AttachmentContentRef(
          attachment: Attachment.fromJson(jsonMap(json, 'attachment')),
        );
      case 'terminal':
        return TerminalContentRef(
          terminalId: jsonString(json, 'terminalId'),
          name: jsonString(json, 'name'),
        );
      case 'page':
        return PageContentRef(
          tabId: jsonString(json, 'tabId'),
          name: jsonString(json, 'name'),
        );
      case 'device':
        return DeviceContentRef(
          deviceId: jsonString(json, 'deviceId'),
          name: jsonString(json, 'name'),
        );
      case 'unsupported':
        return UnsupportedContentRef(label: jsonString(json, 'label'));
      default:
        throw FormatException('Unknown ContentRef kind: ${json['kind']}');
    }
  }

  JsonMap toJson();
}

/// 内联图片（`data` 为编码后的字节）或线程存储中的图片（`blob` 为其 SHA-256）。
final class ImageContentRef extends ContentRef {
  const ImageContentRef({required this.mimeType, this.data, this.blob})
    : assert(
        (data == null) != (blob == null),
        'ImageContentRef requires exactly one of data or blob',
      );

  final String mimeType;
  final String? data;
  final String? blob;

  @override
  JsonMap toJson() => {
    'kind': 'image',
    'mimeType': mimeType,
    if (data != null) 'data': data else 'blob': blob,
  };
}

final class AudioContentRef extends ContentRef {
  const AudioContentRef({
    required this.mimeType,
    required this.data,
    required this.size,
    required this.name,
  });

  final String mimeType;
  final String data;
  final int size;

  /// 资源 URI 中的名字；协议中必有但可为 null。
  final String? name;

  @override
  JsonMap toJson() => {
    'kind': 'audio',
    'mimeType': mimeType,
    'data': data,
    'size': size,
    'name': name,
  };
}

final class VideoContentRef extends ContentRef {
  const VideoContentRef({
    required this.mimeType,
    required this.data,
    required this.size,
    required this.name,
  });

  final String mimeType;
  final String data;
  final int size;
  final String? name;

  @override
  JsonMap toJson() => {
    'kind': 'video',
    'mimeType': mimeType,
    'data': data,
    'size': size,
    'name': name,
  };
}

final class LinkContentRef extends ContentRef {
  const LinkContentRef({required this.uri, required this.name});

  final String uri;
  final String name;

  @override
  JsonMap toJson() => {'kind': 'link', 'uri': uri, 'name': name};
}

final class AttachmentContentRef extends ContentRef {
  const AttachmentContentRef({required this.attachment});

  final Attachment attachment;

  @override
  JsonMap toJson() => {'kind': 'attachment', 'attachment': attachment.toJson()};
}

final class TerminalContentRef extends ContentRef {
  const TerminalContentRef({required this.terminalId, required this.name});

  final String terminalId;
  final String name;

  @override
  JsonMap toJson() => {
    'kind': 'terminal',
    'terminalId': terminalId,
    'name': name,
  };
}

final class PageContentRef extends ContentRef {
  const PageContentRef({required this.tabId, required this.name});

  final String tabId;
  final String name;

  @override
  JsonMap toJson() => {'kind': 'page', 'tabId': tabId, 'name': name};
}

final class DeviceContentRef extends ContentRef {
  const DeviceContentRef({required this.deviceId, required this.name});

  final String deviceId;
  final String name;

  @override
  JsonMap toJson() => {'kind': 'device', 'deviceId': deviceId, 'name': name};
}

final class UnsupportedContentRef extends ContentRef {
  const UnsupportedContentRef({required this.label});

  final String label;

  @override
  JsonMap toJson() => {'kind': 'unsupported', 'label': label};
}

/// 附件类型。
enum AttachmentType {
  image('image'),
  file('file'),
  folder('folder'),
  text('text');

  const AttachmentType(this.wireName);

  final String wireName;

  static AttachmentType fromWire(String value) => values.firstWhere(
    (type) => type.wireName == value,
    orElse: () => throw FormatException('Unknown AttachmentType: $value'),
  );
}

/// 附件发出时的形态。
enum AttachmentSent {
  image('image'),
  embedded('embedded'),
  linked('linked'),
  inline('inline');

  const AttachmentSent(this.wireName);

  final String wireName;

  static AttachmentSent fromWire(String value) => values.firstWhere(
    (sent) => sent.wireName == value,
    orElse: () => throw FormatException('Unknown AttachmentSent: $value'),
  );
}

/// 用户添加的附件。
class Attachment {
  const Attachment({
    required this.id,
    required this.type,
    required this.name,
    required this.uri,
    required this.mimeType,
    required this.size,
    required this.sent,
    required this.thumb,
    required this.blob,
    this.animated,
  });

  factory Attachment.fromJson(JsonMap json) => Attachment(
    id: jsonString(json, 'id'),
    type: AttachmentType.fromWire(jsonString(json, 'type')),
    name: jsonString(json, 'name'),
    uri: jsonStringOrNull(json, 'uri'),
    mimeType: jsonStringOrNull(json, 'mimeType'),
    size: jsonIntOrNull(json, 'size'),
    sent: jsonStringOrNull(json, 'sent') == null
        ? null
        : AttachmentSent.fromWire(jsonString(json, 'sent')),
    thumb: jsonStringOrNull(json, 'thumb'),
    blob: jsonStringOrNull(json, 'blob'),
    animated: json['animated'] == true ? true : null,
  );

  final String id;
  final AttachmentType type;
  final String name;

  /// 原始文件的 `file://` URI；粘贴的图片或文本为 null。
  final String? uri;
  final String? mimeType;

  /// 字节数。
  final int? size;

  /// 发送时的形态；发送前为 null。
  final AttachmentSent? sent;

  /// 图片缩略图（WebP data URL）。
  final String? thumb;

  /// 保存在线程存储中字节的 SHA-256。
  final String? blob;

  /// 多帧动图保持原样并以链接发送。
  final bool? animated;

  JsonMap toJson() => {
    'id': id,
    'type': type.wireName,
    'name': name,
    'uri': uri,
    'mimeType': mimeType,
    'size': size,
    'sent': sent?.wireName,
    'thumb': thumb,
    'blob': blob,
    if (animated == true) 'animated': true,
  };
}
