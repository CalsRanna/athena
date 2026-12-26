import 'package:athena_core/athena_core.dart';

/// 把一批线程补丁应用到会话快照上，返回新的快照（补丁有误时保持原条目不变）。
SessionSnapshot applyPatchBatch(SessionSnapshot snapshot, PatchBatch batch) {
  var session = snapshot.session;
  var entries = List<ThreadEntry>.of(snapshot.entries);

  for (final patch in batch.patches) {
    switch (patch) {
      case EntryAddPatch(:final entry):
        final index = entries.indexWhere((item) => item.id == entry.id);
        if (index >= 0) {
          entries[index] = entry;
        } else {
          entries.add(entry);
        }
      case EntryAppendTextPatch(:final id, :final text):
        final index = entries.indexWhere((item) => item.id == id);
        if (index < 0) break;
        final entry = entries[index];
        final map = entry.toJson();
        if (entry is AgentEntry) {
          map['markdown'] = '${entry.markdown}$text';
        } else if (entry is ThoughtEntry) {
          map['markdown'] = '${entry.markdown}$text';
        } else if (entry is CompactionEntry) {
          map['summary'] = '${entry.summary}$text';
        } else {
          break;
        }
        entries[index] = ThreadEntry.fromJson(map);
      case EntryAppendOutputPatch(:final id, :final text):
        final index = entries.indexWhere((item) => item.id == id);
        if (index < 0) break;
        final entry = entries[index];
        if (entry is! ToolEntry) break;
        final content = List<ToolContent>.of(entry.content);
        if (content.isNotEmpty && content.last is MarkdownToolContent) {
          final last = content.last as MarkdownToolContent;
          content[content.length - 1] = MarkdownToolContent(
            markdown: '${last.markdown}$text',
            trailingNewline: last.trailingNewline,
          );
        } else {
          content.add(MarkdownToolContent(markdown: text));
        }
        entries[index] = ThreadEntry.fromJson({
          ...entry.toJson(),
          'content': content.map((item) => item.toJson()).toList(),
        });
      case EntryUpdatePatch(:final id, :final changes):
        final index = entries.indexWhere((item) => item.id == id);
        if (index < 0) break;
        entries[index] = ThreadEntry.fromJson({
          ...entries[index].toJson(),
          ...changes,
        });
      case SessionUpdatePatch(:final changes):
        session = SessionView.fromJson({...session.toJson(), ...changes});
      case ThreadResetPatch():
        entries = [];
      case ThreadTruncatePatch(:final id):
        final index = entries.indexWhere((item) => item.id == id);
        if (index >= 0) entries.removeRange(index, entries.length);
    }
  }

  return SessionSnapshot(
    session: session,
    entries: entries,
    seq: batch.seq,
    epoch: batch.epoch ?? snapshot.epoch,
    hostNow: snapshot.hostNow,
    older: snapshot.older,
    plan: snapshot.plan,
  );
}
