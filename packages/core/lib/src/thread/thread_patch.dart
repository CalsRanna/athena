/// 线程补丁（移植自 Kettu `src/shared/thread.ts` 的 Patch / PatchBatch）。
library;

import '../protocol/json.dart';
import 'thread_entry.dart';

/// 增量修改线程或会话视图的一条补丁。
sealed class Patch {
  const Patch();

  factory Patch.fromJson(JsonMap json) {
    switch (json['op']) {
      case 'entry.add':
        return EntryAddPatch(
          entry: ThreadEntry.fromJson(jsonMap(json, 'entry')),
        );
      case 'entry.appendText':
        return EntryAppendTextPatch(
          id: jsonString(json, 'id'),
          text: jsonString(json, 'text'),
        );
      case 'entry.appendOutput':
        return EntryAppendOutputPatch(
          id: jsonString(json, 'id'),
          text: jsonString(json, 'text'),
        );
      case 'entry.update':
        return EntryUpdatePatch(
          id: jsonString(json, 'id'),
          changes: jsonMap(json, 'changes'),
        );
      case 'session.update':
        return SessionUpdatePatch(changes: jsonMap(json, 'changes'));
      case 'thread.reset':
        return const ThreadResetPatch();
      case 'thread.truncate':
        return ThreadTruncatePatch(id: jsonString(json, 'id'));
      default:
        throw FormatException('Unknown Patch op: ${json['op']}');
    }
  }

  JsonMap toJson();
}

/// 新增一条线程条目。
final class EntryAddPatch extends Patch {
  const EntryAddPatch({required this.entry});

  final ThreadEntry entry;

  @override
  JsonMap toJson() => {'op': 'entry.add', 'entry': entry.toJson()};
}

/// 向 Agent / Thought 的 markdown 或压缩摘要追加文本。
final class EntryAppendTextPatch extends Patch {
  const EntryAppendTextPatch({required this.id, required this.text});

  final String id;
  final String text;

  @override
  JsonMap toJson() => {'op': 'entry.appendText', 'id': id, 'text': text};
}

/// 向流式命令输出追加片段。
final class EntryAppendOutputPatch extends Patch {
  const EntryAppendOutputPatch({required this.id, required this.text});

  final String id;
  final String text;

  @override
  JsonMap toJson() => {'op': 'entry.appendOutput', 'id': id, 'text': text};
}

/// 更新条目的一部分字段；`kind` 与 `id` 永不变更。
///
/// `changes` 保持原始 JSON，对应 Kettu 的 `EntryChanges`（各条目字段的 Partial）。
final class EntryUpdatePatch extends Patch {
  const EntryUpdatePatch({required this.id, required this.changes});

  final String id;
  final JsonMap changes;

  @override
  JsonMap toJson() => {'op': 'entry.update', 'id': id, 'changes': changes};
}

/// 更新会话视图的一部分字段（`Partial<SessionView>`）。
final class SessionUpdatePatch extends Patch {
  const SessionUpdatePatch({required this.changes});

  final JsonMap changes;

  @override
  JsonMap toJson() => {'op': 'session.update', 'changes': changes};
}

/// 在会话/线程回放前清空当前线程。
final class ThreadResetPatch extends Patch {
  const ThreadResetPatch();

  @override
  JsonMap toJson() => const {'op': 'thread.reset'};
}

/// 截断到指定条目之前：该条目及其之后的内容移除。
final class ThreadTruncatePatch extends Patch {
  const ThreadTruncatePatch({required this.id});

  final String id;

  @override
  JsonMap toJson() => {'op': 'thread.truncate', 'id': id};
}

/// 一批按顺序应用的线程补丁。
class PatchBatch {
  const PatchBatch({
    required this.sessionId,
    required this.seq,
    this.from,
    this.epoch,
    required this.patches,
  });

  factory PatchBatch.fromJson(JsonMap json) => PatchBatch(
    sessionId: jsonString(json, 'sessionId'),
    seq: jsonInt(json, 'seq'),
    from: jsonIntOrNull(json, 'from'),
    epoch: jsonStringOrNull(json, 'epoch'),
    patches: jsonList(json, 'patches')
        .map((item) => Patch.fromJson(jsonValueMap(item, r'$.patches[]')))
        .toList(growable: false),
  );

  final String sessionId;
  final int seq;

  /// 合并多个批次时首条的 seq。
  final int? from;

  /// 主机本次启动的标识；旧版主机不带此字段。
  final String? epoch;
  final List<Patch> patches;

  JsonMap toJson() => {
    'sessionId': sessionId,
    'seq': seq,
    ...withOptional({}, 'from', from),
    ...withOptional({}, 'epoch', epoch),
    'patches': patches.map((patch) => patch.toJson()).toList(),
  };
}
