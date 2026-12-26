import 'dart:convert';

import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

Object? _roundTripJson(Object? value) => jsonDecode(jsonEncode(value));

JsonMap _wire(Object? value) => _roundTripJson(value)! as JsonMap;

Map<String, Object?> _summaryFixture() => {
  'id': 's1',
  'agentId': 'claude-code',
  'projectPath': '/repo',
  'scratch': false,
  'title': null,
  'status': 'ready',
  'attention': 'none',
  'permissionCount': 0,
  'createdAt': 1700000000000,
  'updatedAt': 1700000000001,
  'parentId': null,
  'origin': 'user',
  'description': null,
  'missing': false,
  'branch': null,
  'pinnedAt': null,
  'archivedAt': null,
  'acpSessionId': null,
  'model': 'sonnet',
  // Kettu 中必有、Athena 尚未建模的字段，解码时应忽略。
  'routine': null,
  'pr': null,
};

Map<String, Object?> _sessionViewFixture() => {
  'id': 's1',
  'agentId': 'claude-code',
  'projectPath': '/repo',
  'acpSessionId': 'acp-1',
  'status': 'running',
  'title': 'Fix the bug',
  'error': null,
  'turnStartedAt': 1700000000100,
  'turnStartUsed': 1200,
  'createdAt': 1700000000000,
  'updatedAt': 1700000000001,
  'parentId': null,
  'origin': 'user',
  'queuePaused': false,
  // 尚未建模的字段。
  'config': <Object?>[],
  'commands': <Object?>[],
  'usage': null,
  'subagent': null,
  'routine': null,
  'queue': <Object?>[],
};

void main() {
  test('UserContent text round-trips with command', () {
    const content = TextUserContent(
      text: 'expanded prompt',
      command: CommandRun(
        name: 'review',
        origin: PluginCommandOrigin(id: 'p1', name: 'lint', title: 'Lint'),
        sent: 'expanded prompt',
      ),
      asWritten: true,
    );
    final wire = _wire(content.toJson());
    expect(wire['type'], 'text');
    final decoded = UserContent.fromJson(wire) as TextUserContent;
    expect(decoded.toJson(), content.toJson());
  });

  test('UserContent ref round-trips', () {
    const content = RefUserContent(
      ref: LinkContentRef(uri: 'https://example.com', name: 'example'),
    );
    final decoded = UserContent.fromJson(_wire(content.toJson()));
    expect(decoded.toJson(), content.toJson());
  });

  group('ContentRef', () {
    test('image data and image blob', () {
      const inline = ImageContentRef(mimeType: 'image/png', data: 'aGVsbG8=');
      expect(
        ContentRef.fromJson(_wire(inline.toJson())).toJson(),
        inline.toJson(),
      );

      const stored = ImageContentRef(
        mimeType: 'image/png',
        blob:
            '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      );
      final wire = _wire(stored.toJson());
      expect(wire.containsKey('blob'), isTrue);
      expect(wire.containsKey('data'), isFalse);
      expect(ContentRef.fromJson(wire).toJson(), stored.toJson());
    });

    test('audio, video and link', () {
      const refs = <ContentRef>[
        AudioContentRef(
          mimeType: 'audio/wav',
          data: 'AA==',
          size: 1,
          name: null,
        ),
        VideoContentRef(
          mimeType: 'video/mp4',
          data: 'AA==',
          size: 1,
          name: 'clip.mp4',
        ),
        LinkContentRef(uri: 'https://example.com', name: 'example'),
        TerminalContentRef(terminalId: 't1', name: 'zsh'),
        PageContentRef(tabId: 'tab1', name: 'docs'),
        DeviceContentRef(deviceId: 'd1', name: 'iPhone'),
        UnsupportedContentRef(label: 'unknown block'),
      ];
      for (final ref in refs) {
        expect(ContentRef.fromJson(_wire(ref.toJson())).toJson(), ref.toJson());
      }
    });

    test('attachment keeps nullable fields', () {
      const ref = AttachmentContentRef(
        attachment: Attachment(
          id: 'a1',
          type: AttachmentType.image,
          name: 'Image 1',
          uri: null,
          mimeType: 'image/png',
          size: 2048,
          sent: AttachmentSent.image,
          thumb: null,
          blob: 'abc',
          animated: true,
        ),
      );
      final wire = _wire(ref.toJson());
      final attachment = wire['attachment']! as Map<String, Object?>;
      expect(attachment.containsKey('uri'), isTrue);
      expect(attachment['uri'], isNull);
      expect(ContentRef.fromJson(wire).toJson(), ref.toJson());
    });
  });

  group('ThreadEntry', () {
    test('user entry with text content', () {
      const entry = UserEntry(
        id: 'e1',
        content: [TextUserContent(text: 'hello')],
        at: 1700000000000,
        steered: true,
      );
      final wire = _wire(entry.toJson());
      expect(wire['kind'], 'user');
      expect(ThreadEntry.fromJson(wire).toJson(), entry.toJson());
    });

    test('agent and thought entries', () {
      const agent = AgentEntry(
        id: 'e2',
        markdown: 'Hi **there**',
        attachments: [LinkContentRef(uri: 'https://x', name: 'x')],
        streaming: true,
      );
      expect(
        ThreadEntry.fromJson(_wire(agent.toJson())).toJson(),
        agent.toJson(),
      );

      const thought = ThoughtEntry(
        id: 'e3',
        markdown: 'thinking...',
        streaming: false,
        durationMs: 420,
      );
      expect(
        ThreadEntry.fromJson(_wire(thought.toJson())).toJson(),
        thought.toJson(),
      );
    });

    test('tool entry with permission, diff content and result', () {
      const entry = ToolEntry(
        id: 'e4',
        title: 'Edit file',
        toolKind: ToolKind.edit,
        status: ToolStatus.pending,
        content: [
          DiffToolContent(
            path: 'lib/main.dart',
            oldText: 'old\n',
            newText: 'new\n',
            oldStart: 1,
            newStart: 1,
            hunks: [
              DiffHunk(
                oldStart: 1,
                newStart: 1,
                oldText: 'old\n',
                newText: 'new\n',
                atStart: true,
              ),
            ],
          ),
          MarkdownToolContent(markdown: '```dart\nprint(1);\n```'),
        ],
        locations: [ToolLocation(path: 'lib/main.dart', line: 3)],
        permission: PendingPermission(
          requestId: 'req-1',
          options: [
            PermissionOption(
              id: 'allow',
              name: 'Allow once',
              kind: PermissionKind.allowOnce,
              preferred: true,
            ),
          ],
          risk: PermissionRisk.safe,
          questions: [
            PendingQuestion(
              header: 'Plan',
              question: 'Proceed?',
              multiSelect: false,
              options: [QuestionOption(label: 'Yes')],
              allowsText: false,
              secret: false,
            ),
          ],
        ),
        permissionResult: PermissionOptionResult(
          optionId: 'allow',
          kind: PermissionKind.allowOnce,
          by: PermissionResultBy.task,
          note: 'ok',
        ),
        rawInput: 'apply_patch',
        description: 'Edit the entry file',
        label: 'patch',
      );

      final wire = _wire(entry.toJson());
      expect(wire['kind'], 'tool');
      expect(wire['toolKind'], 'edit');
      expect(wire['status'], 'pending');
      expect(wire['permissionResult'], isA<Map<String, Object?>>());
      final decoded = ThreadEntry.fromJson(wire) as ToolEntry;
      expect(decoded.toJson(), entry.toJson());
    });

    test('tool entry keeps null permission and permissionResult', () {
      const entry = ToolEntry(
        id: 'e5',
        title: 'Read file',
        toolKind: ToolKind.read,
        status: ToolStatus.completed,
        content: [MarkdownToolContent(markdown: 'ok')],
        locations: [],
        permission: null,
        permissionResult: null,
      );
      final wire = _wire(entry.toJson());
      expect(wire.containsKey('permission'), isTrue);
      expect(wire['permission'], isNull);
      expect(wire.containsKey('permissionResult'), isTrue);
      expect(ThreadEntry.fromJson(wire).toJson(), entry.toJson());
    });

    test('permission result variants', () {
      const cancelled = ToolEntry(
        id: 'e6',
        title: 'Run',
        toolKind: ToolKind.execute,
        status: ToolStatus.cancelled,
        content: [],
        locations: [],
        permission: null,
        permissionResult: PermissionCancelled(),
      );
      final cancelledWire = _wire(cancelled.toJson());
      expect(cancelledWire['permissionResult'], 'cancelled');
      expect(ThreadEntry.fromJson(cancelledWire).toJson(), cancelled.toJson());

      const withdrawn = ToolEntry(
        id: 'e7',
        title: 'Run',
        toolKind: ToolKind.execute,
        status: ToolStatus.cancelled,
        content: [],
        locations: [],
        permission: null,
        permissionResult: PermissionWithdrawn(),
      );
      final withdrawnWire = _wire(withdrawn.toJson());
      expect(withdrawnWire['permissionResult'], 'withdrawn');
      expect(ThreadEntry.fromJson(withdrawnWire).toJson(), withdrawn.toJson());
    });

    test('subagent, plan, notice, compaction entries', () {
      const entries = <ThreadEntry>[
        SubagentEntry(id: 'e8', sessionId: 'child-1'),
        PlanEntry(
          id: 'e9',
          items: [
            PlanItem(
              content: 'step one',
              priority: PlanPriority.high,
              status: PlanStatus.inProgress,
              sessionIds: ['child-1'],
            ),
          ],
        ),
        NoticeEntry(
          id: 'e10',
          severity: NoticeSeverity.warning,
          title: 'Out of credit',
          description: 'Top up to continue',
          cause: 'out_of_credit',
          model: 'sonnet',
        ),
        CompactionEntry(
          id: 'e11',
          status: CompactionStatus.completed,
          summary: 'summarized',
          trigger: CompactionTrigger.idle,
        ),
      ];
      for (final entry in entries) {
        expect(
          ThreadEntry.fromJson(_wire(entry.toJson())).toJson(),
          entry.toJson(),
        );
      }
    });

    test('turn_end with usage', () {
      const entry = TurnEndEntry(
        id: 'e12',
        stopReason: StopReason.endTurn,
        durationMs: 3000,
        used: 1200,
        usage: TurnUsage(
          models: [
            TurnModelUsage(
              model: 'sonnet',
              input: 100,
              output: 50,
              reasoning: 10,
              cacheRead: 20,
              cacheWrite: 5,
              costUsd: 0.01,
            ),
          ],
          costUsd: 0.01,
          subscription: true,
          pricesAsOf: '2026-01-01',
        ),
      );
      final wire = _wire(entry.toJson());
      expect(wire['kind'], 'turn_end');
      expect(wire['stopReason'], 'end_turn');
      expect(ThreadEntry.fromJson(wire).toJson(), entry.toJson());
    });

    test('rejects unported kinds with a clear error', () {
      expect(
        () => ThreadEntry.fromJson({'kind': 'artifact', 'id': 'x'}),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('artifact'),
          ),
        ),
      );
    });
  });

  group('PatchBatch', () {
    test('round-trips every patch op', () {
      const batch = PatchBatch(
        sessionId: 's1',
        seq: 5,
        from: 3,
        epoch: 'boot-1',
        patches: [
          EntryAddPatch(
            entry: AgentEntry(
              id: 'e1',
              markdown: 'hi',
              attachments: [],
              streaming: true,
            ),
          ),
          EntryAppendTextPatch(id: 'e1', text: ' more'),
          EntryAppendOutputPatch(id: 'e2', text: 'line\n'),
          EntryUpdatePatch(id: 'e1', changes: {'streaming': false}),
          SessionUpdatePatch(changes: {'status': 'ready'}),
          ThreadResetPatch(),
          ThreadTruncatePatch(id: 'e1'),
        ],
      );
      final wire = _wire(batch.toJson());
      final decoded = PatchBatch.fromJson(wire);
      expect(decoded.toJson(), batch.toJson());
      expect((wire['patches']! as List).map((patch) => (patch as Map)['op']), [
        'entry.add',
        'entry.appendText',
        'entry.appendOutput',
        'entry.update',
        'session.update',
        'thread.reset',
        'thread.truncate',
      ]);
    });

    test('rejects unknown patch op', () {
      expect(
        () => PatchBatch.fromJson({
          'sessionId': 's1',
          'seq': 1,
          'patches': [
            {'op': 'entry.future'},
          ],
        }),
        throwsFormatException,
      );
    });
  });

  group('Host events and session models', () {
    test('SessionSummary accepts Kettu fields and ignores unmodeled ones', () {
      final summary = SessionSummary.fromJson(_summaryFixture());
      expect(summary.id, 's1');
      expect(summary.status, SessionStatus.ready);
      expect(summary.attention, SessionAttention.none);
      expect(summary.origin, SessionOrigin.user);
      expect(summary.model, 'sonnet');

      final roundTripped = SessionSummary.fromJson(_wire(summary.toJson()));
      expect(roundTripped.toJson(), summary.toJson());
    });

    test('SessionSnapshot round-trips', () {
      final snapshot = SessionSnapshot.fromJson({
        'session': _sessionViewFixture(),
        'entries': [
          {
            'kind': 'user',
            'id': 'e1',
            'content': [
              {'type': 'text', 'text': 'hello'},
            ],
          },
          {
            'kind': 'agent',
            'id': 'e2',
            'markdown': 'hi',
            'attachments': <Object?>[],
            'streaming': false,
          },
        ],
        'seq': 2,
        'epoch': 'boot-1',
        'older': null,
        'plan': null,
      });
      expect(snapshot.session.id, 's1');
      expect(snapshot.session.status, SessionStatus.running);
      expect(snapshot.entries, hasLength(2));
      expect(snapshot.epoch, 'boot-1');
      expect(snapshot.older, isNull);
      expect(snapshot.plan, isNull);

      final roundTripped = SessionSnapshot.fromJson(_wire(snapshot.toJson()));
      expect(roundTripped.toJson(), snapshot.toJson());
    });

    test('OlderPage and PageWindow round-trip', () {
      const page = OlderPage(
        entries: [ThoughtEntry(id: 'e1', markdown: 'hmm', streaming: false)],
        older: 4,
      );
      expect(OlderPage.fromJson(_wire(page.toJson())).toJson(), page.toJson());

      const window = PageWindow(entries: [], older: null, newer: 9);
      expect(
        PageWindow.fromJson(_wire(window.toJson())).toJson(),
        window.toJson(),
      );
    });

    test('SessionSummary round-trips worktree info', () {
      final fixture = _summaryFixture()
        ..['worktree'] = {
          'path': '/home/wt/s1',
          'branch': 'athena/s1',
          'base': 'main',
          'baseOid': 'abc123',
          'state': 'ready',
        };
      final summary = SessionSummary.fromJson(fixture);
      expect(summary.worktree?.branch, 'athena/s1');
      expect(summary.worktree?.path, '/home/wt/s1');
      expect(
        SessionSummary.fromJson(_wire(summary.toJson())).toJson(),
        summary.toJson(),
      );
    });

    test('HostEvent round-trips the ported events', () {
      final summary = SessionSummary.fromJson(_summaryFixture());
      final events = <HostEvent>[
        SessionSummaryEvent(summary: summary, rev: 3),
        SessionPatchesEvent(
          batch: const PatchBatch(
            sessionId: 's1',
            seq: 1,
            patches: [ThreadResetPatch()],
          ),
        ),
        const SessionRemovedEvent(sessionId: 's1', rev: 4),
      ];
      for (final event in events) {
        final wire = _wire(event.toJson());
        final decoded = HostEvent.fromJson(wire);
        expect(decoded.runtimeType, event.runtimeType);
        expect(decoded.toJson(), event.toJson());
      }
    });

    test('unknown host events are preserved and ignorable', () {
      final raw = <String, Object?>{'type': 'artifacts.changed', 'extra': 1};
      final event = HostEvent.fromJson(raw);
      expect(event, isA<UnknownHostEvent>());
      expect(event.type, 'artifacts.changed');
      expect(event.toJson(), raw);
    });

    test('session params round-trip', () {
      const create = SessionsCreateParams(
        agentId: 'claude-code',
        projectPath: '/repo',
        prompt: [TextUserContent(text: 'hello')],
        options: {'mode': 'auto', 'fast': true},
        language: 'zh-CN',
        requestId: 'req-1',
      );
      expect(
        SessionsCreateParams.fromJson(_wire(create.toJson())).toJson(),
        create.toJson(),
      );

      const list = SessionsListParams(projectPath: '/repo', since: 10);
      expect(
        SessionsListParams.fromJson(_wire(list.toJson())).toJson(),
        list.toJson(),
      );

      const prompt = SessionsPromptParams(
        sessionId: 's1',
        content: [TextUserContent(text: 'next')],
      );
      expect(
        SessionsPromptParams.fromJson(_wire(prompt.toJson())).toJson(),
        prompt.toJson(),
      );

      const snapshot = SessionsSnapshotParams(sessionId: 's1', from: 2);
      expect(
        SessionsSnapshotParams.fromJson(_wire(snapshot.toJson())).toJson(),
        snapshot.toJson(),
      );
    });

    test('PermissionsRespondParams round-trips', () {
      const params = PermissionsRespondParams(
        sessionId: 's1',
        requestId: 'req-1',
        optionId: 'allow',
        note: 'ok',
        answers: [
          QuestionAnswer(question: 0, choices: [1], text: 'yes'),
        ],
      );
      final decoded = PermissionsRespondParams.fromJson(_wire(params.toJson()));
      expect(decoded.toJson(), params.toJson());
      expect(HostMethods.permissionsRespond, 'permissions.respond');
    });

    test('AgentInfo and agents list decoding', () {
      const info = AgentInfo(
        id: 'claude-code',
        name: 'Claude Code',
        available: true,
        executable: 'claude',
      );
      final decoded = AgentInfo.fromJson(_wire(info.toJson()));
      expect(decoded.toJson(), info.toJson());

      const fake = AgentInfo(id: 'fake', name: 'Fake Agent', available: true);
      expect(fake.toJson().containsKey('executable'), isFalse);

      final list = decodeAgentInfos([info.toJson(), fake.toJson()]);
      expect(list.map((agent) => agent.id), ['claude-code', 'fake']);
      expect(HostMethods.agentsList, 'agents.list');
    });

    test('SessionListDelta and list result decoding', () {
      final summary = SessionSummary.fromJson(_summaryFixture());
      final delta = SessionListDelta(
        revision: 4,
        full: false,
        changed: [summary],
        removed: ['old-1'],
      );
      final decoded = SessionListDelta.fromJson(_wire(delta.toJson()));
      expect(decoded.toJson(), delta.toJson());

      final full = decodeSessionsListResult([summary.toJson()]);
      expect(full, isA<List<SessionSummary>>());
      expect((full as List<SessionSummary>).single.id, 's1');

      final incremental = decodeSessionsListResult(delta.toJson());
      expect(incremental, isA<SessionListDelta>());
      expect((incremental as SessionListDelta).removed, ['old-1']);
    });
  });
}
