import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/src/patch_apply.dart';
import 'package:flutter_test/flutter_test.dart';

SessionView _session() => const SessionView(
  id: 's1',
  agentId: 'fake',
  projectPath: '/tmp/project',
  acpSessionId: null,
  status: SessionStatus.ready,
  title: null,
  error: null,
  turnStartedAt: null,
  turnStartUsed: null,
  createdAt: 1,
  updatedAt: 1,
  parentId: null,
  origin: SessionOrigin.user,
  queuePaused: false,
);

SessionSnapshot _snapshot({
  List<ThreadEntry> entries = const [],
  int seq = 0,
}) => SessionSnapshot(
  session: _session(),
  entries: entries,
  seq: seq,
  epoch: 'epoch-1',
  older: null,
  plan: null,
);

void main() {
  test('applies entry.add and session.update', () {
    final snapshot = applyPatchBatch(
      _snapshot(),
      const PatchBatch(
        sessionId: 's1',
        seq: 1,
        patches: [
          EntryAddPatch(
            entry: UserEntry(
              id: 'e1',
              content: [TextUserContent(text: 'hello')],
            ),
          ),
          SessionUpdatePatch(
            changes: {
              'status': 'running',
              'title': 'hello',
              'turnStartedAt': 1000,
            },
          ),
        ],
      ),
    );

    expect(snapshot.seq, 1);
    expect(snapshot.entries.single, isA<UserEntry>());
    expect(snapshot.session.status, SessionStatus.running);
    expect(snapshot.session.title, 'hello');
    expect(snapshot.session.turnStartedAt, 1000);
  });

  test('appends text to thought, agent and compaction entries', () {
    var snapshot = _snapshot(
      seq: 1,
      entries: const [
        ThoughtEntry(id: 't1', markdown: 'a', streaming: true),
        AgentEntry(id: 'a1', markdown: 'hel', attachments: [], streaming: true),
        CompactionEntry(
          id: 'c1',
          status: CompactionStatus.completed,
          summary: 'sum',
        ),
      ],
    );

    snapshot = applyPatchBatch(
      snapshot,
      const PatchBatch(
        sessionId: 's1',
        seq: 2,
        patches: [
          EntryAppendTextPatch(id: 't1', text: 'b'),
          EntryAppendTextPatch(id: 'a1', text: 'lo'),
          EntryAppendTextPatch(id: 'c1', text: 'mary'),
        ],
      ),
    );

    expect((snapshot.entries[0] as ThoughtEntry).markdown, 'ab');
    expect((snapshot.entries[1] as AgentEntry).markdown, 'hello');
    expect((snapshot.entries[2] as CompactionEntry).summary, 'summary');
  });

  test('applies entry.update by merging json fields', () {
    var snapshot = _snapshot(
      seq: 1,
      entries: const [
        ThoughtEntry(id: 't1', markdown: 'a', streaming: true),
        AgentEntry(id: 'a1', markdown: 'hi', attachments: [], streaming: true),
      ],
    );

    snapshot = applyPatchBatch(
      snapshot,
      const PatchBatch(
        sessionId: 's1',
        seq: 2,
        patches: [
          EntryUpdatePatch(
            id: 't1',
            changes: {'streaming': false, 'durationMs': 12},
          ),
          EntryUpdatePatch(id: 'a1', changes: {'streaming': false}),
        ],
      ),
    );

    expect((snapshot.entries[0] as ThoughtEntry).streaming, isFalse);
    expect((snapshot.entries[0] as ThoughtEntry).durationMs, 12);
    expect((snapshot.entries[1] as AgentEntry).streaming, isFalse);
  });

  test('updates tool content and appends output', () {
    var snapshot = _snapshot(
      seq: 1,
      entries: const [
        ToolEntry(
          id: 'x1',
          title: 'read',
          toolKind: ToolKind.read,
          status: ToolStatus.inProgress,
          content: [],
          locations: [],
          permission: null,
          permissionResult: null,
        ),
      ],
    );

    snapshot = applyPatchBatch(
      snapshot,
      const PatchBatch(
        sessionId: 's1',
        seq: 2,
        patches: [
          EntryUpdatePatch(
            id: 'x1',
            changes: {
              'status': 'completed',
              'content': [
                {'type': 'markdown', 'markdown': 'first'},
              ],
            },
          ),
        ],
      ),
    );
    var tool = snapshot.entries.single as ToolEntry;
    expect(tool.status, ToolStatus.completed);
    expect((tool.content.single as MarkdownToolContent).markdown, 'first');

    snapshot = applyPatchBatch(
      snapshot,
      const PatchBatch(
        sessionId: 's1',
        seq: 3,
        patches: [EntryAppendOutputPatch(id: 'x1', text: ' second')],
      ),
    );
    tool = snapshot.entries.single as ToolEntry;
    expect(
      (tool.content.single as MarkdownToolContent).markdown,
      'first second',
    );
  });

  test('handles thread.truncate and thread.reset', () {
    final entries = [
      const UserEntry(
        id: 'e1',
        content: [TextUserContent(text: 'one')],
      ),
      const UserEntry(
        id: 'e2',
        content: [TextUserContent(text: 'two')],
      ),
      const UserEntry(
        id: 'e3',
        content: [TextUserContent(text: 'three')],
      ),
    ];
    final truncated = applyPatchBatch(
      _snapshot(entries: entries),
      const PatchBatch(
        sessionId: 's1',
        seq: 1,
        patches: [ThreadTruncatePatch(id: 'e2')],
      ),
    );
    expect(truncated.entries.map((entry) => entry.id), ['e1']);

    final reset = applyPatchBatch(
      _snapshot(entries: entries),
      const PatchBatch(sessionId: 's1', seq: 1, patches: [ThreadResetPatch()]),
    );
    expect(reset.entries, isEmpty);
  });

  test('ignores patches for unknown entries without failing', () {
    final snapshot = applyPatchBatch(
      _snapshot(),
      const PatchBatch(
        sessionId: 's1',
        seq: 1,
        patches: [
          EntryAppendTextPatch(id: 'missing', text: 'x'),
          EntryUpdatePatch(id: 'missing', changes: {'status': 'completed'}),
          ThreadTruncatePatch(id: 'missing'),
        ],
      ),
    );
    expect(snapshot.entries, isEmpty);
    expect(snapshot.seq, 1);
  });
}
