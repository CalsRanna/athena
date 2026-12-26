import 'dart:async';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/main.dart';
import 'package:athena_desktop/src/daemon_client.dart';
import 'package:athena_desktop/src/workbench_controller.dart';
import 'package:athena_desktop/ui/athena_workbench_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _endpoint = DaemonEndpoint(
  host: '127.0.0.1',
  port: 4567,
  token: 'token',
  pid: 1,
);

const _summary = SessionSummary(
  id: 's1',
  agentId: 'fake',
  projectPath: '/tmp/project',
  scratch: false,
  title: '面板测试',
  status: SessionStatus.ready,
  attention: SessionAttention.none,
  permissionCount: 0,
  createdAt: 1,
  updatedAt: 1,
  parentId: null,
  origin: SessionOrigin.user,
  description: null,
  missing: false,
  branch: null,
  pinnedAt: null,
  archivedAt: null,
  acpSessionId: null,
  model: null,
);

const _snapshot = SessionSnapshot(
  session: SessionView(
    id: 's1',
    agentId: 'fake',
    projectPath: '/tmp/project',
    acpSessionId: null,
    status: SessionStatus.ready,
    title: '面板测试',
    error: null,
    turnStartedAt: null,
    turnStartUsed: null,
    createdAt: 1,
    updatedAt: 1,
    parentId: null,
    origin: SessionOrigin.user,
    queuePaused: false,
  ),
  entries: [],
  seq: 0,
  epoch: 'epoch-1',
  older: null,
  plan: null,
);

class _ArtifactsConnection implements DaemonConnection {
  final _events = StreamController<HostEvent>.broadcast();
  final _closed = StreamController<void>.broadcast();
  final List<Artifact> artifacts = [];
  final List<ArtifactComment> comments = [];
  int _comment = 0;

  @override
  Stream<HostEvent> get events => _events.stream;

  @override
  Stream<void> get onClosed => _closed.stream;

  @override
  bool get isConnected => true;

  @override
  Future<void> connect(DaemonEndpoint endpoint) async {}

  Artifact copyWithPublished(Artifact artifact, {required bool published}) =>
      Artifact(
        id: artifact.id,
        title: artifact.title,
        kind: artifact.kind,
        currentVersion: artifact.currentVersion,
        versions: artifact.versions,
        createdAt: artifact.createdAt,
        updatedAt: artifact.updatedAt,
        publishedVersion: published ? artifact.currentVersion : null,
        publishedAt: published ? 5000 : null,
      );

  @override
  Future<Object?> request(String method, Object? params) async {
    switch (method) {
      case HostMethods.agentsList:
        return [
          const AgentInfo(
            id: 'fake',
            name: 'Fake Agent',
            available: true,
          ).toJson(),
        ];
      case HostMethods.sessionsList:
        return [_summary.toJson()];
      case HostMethods.sessionsOpen:
        return _snapshot.toJson();
      case HostMethods.sessionsWatch:
        return null;
      case HostMethods.artifactsList:
        return [for (final artifact in artifacts) artifact.toJson()];
      case HostMethods.artifactsCreate:
        final parsed = ArtifactCreateParams.fromJson(
          (params! as Map).cast<String, Object?>(),
        );
        final artifact = Artifact(
          id: 'a-1',
          title: parsed.title,
          kind: parsed.kind,
          currentVersion: 1,
          versions: [
            ArtifactVersion(
              version: 1,
              content: parsed.content,
              note: parsed.note,
              createdAt: 1000,
            ),
          ],
          createdAt: 1000,
          updatedAt: 1000,
          publishedVersion: null,
          publishedAt: null,
        );
        artifacts.insert(0, artifact);
        return artifact.toJson();
      case HostMethods.artifactsUpdate:
        final parsed = ArtifactUpdateParams.fromJson(
          (params! as Map).cast<String, Object?>(),
        );
        final index = artifacts.indexWhere((item) => item.id == parsed.id);
        final existing = artifacts[index];
        final version = existing.currentVersion + 1;
        final updated = Artifact(
          id: existing.id,
          title: parsed.title ?? existing.title,
          kind: existing.kind,
          currentVersion: version,
          versions: [
            ...existing.versions,
            ArtifactVersion(
              version: version,
              content: parsed.content,
              note: parsed.note,
              createdAt: 2000,
            ),
          ],
          createdAt: existing.createdAt,
          updatedAt: 2000,
          publishedVersion: existing.publishedVersion,
          publishedAt: existing.publishedAt,
        );
        artifacts[index] = updated;
        return updated.toJson();
      case HostMethods.artifactsRevert:
        final parsed = ArtifactRevertParams.fromJson(
          (params! as Map).cast<String, Object?>(),
        );
        final index = artifacts.indexWhere((item) => item.id == parsed.id);
        final existing = artifacts[index];
        final target = existing.versions.firstWhere(
          (item) => item.version == parsed.version,
        );
        final version = existing.currentVersion + 1;
        final updated = Artifact(
          id: existing.id,
          title: existing.title,
          kind: existing.kind,
          currentVersion: version,
          versions: [
            ...existing.versions,
            ArtifactVersion(
              version: version,
              content: target.content,
              note: '还原到版本 ${target.version}',
              createdAt: 3000,
            ),
          ],
          createdAt: existing.createdAt,
          updatedAt: 3000,
          publishedVersion: existing.publishedVersion,
          publishedAt: existing.publishedAt,
        );
        artifacts[index] = updated;
        return updated.toJson();
      case HostMethods.artifactsDelete:
        final id = (params! as Map)['id'] as String;
        artifacts.removeWhere((item) => item.id == id);
        return null;
      case HostMethods.artifactsCommentsList:
        final artifactId = (params! as Map)['artifactId'] as String;
        return [
          for (final comment in comments)
            if (comment.artifactId == artifactId) comment.toJson(),
        ];
      case HostMethods.artifactsCommentsAdd:
        final parsed = ArtifactCommentAddParams.fromJson(
          (params! as Map).cast<String, Object?>(),
        );
        final comment = ArtifactComment(
          id: 'c-${++_comment}',
          artifactId: parsed.artifactId,
          version: parsed.version ?? 1,
          anchor: parsed.anchor,
          text: parsed.text,
          resolved: false,
          createdAt: 1500,
        );
        comments.add(comment);
        return comment.toJson();
      case HostMethods.artifactsCommentsResolve:
        final parsed = ArtifactCommentResolveParams.fromJson(
          (params! as Map).cast<String, Object?>(),
        );
        final index = comments.indexWhere(
          (item) => item.id == parsed.commentId,
        );
        final updated = comments[index].copyWith(resolved: true);
        comments[index] = updated;
        return updated.toJson();
      case HostMethods.artifactsExport:
        return const ArtifactExportResult(
          format: 'pptx',
          fileName: '季度汇报-v1.pptx',
          path: '/tmp/export/季度汇报-v1.pptx',
          sizeBytes: 2048,
        ).toJson();
      case HostMethods.artifactsPublish:
        final id = (params! as Map)['id'] as String;
        final index = artifacts.indexWhere((item) => item.id == id);
        artifacts[index] = copyWithPublished(artifacts[index], published: true);
        return ArtifactPublishResult(
          url: 'http://127.0.0.1:4567/p/$id',
          version: artifacts[index].currentVersion,
          publishedAt: 5000,
        ).toJson();
      case HostMethods.artifactsUnpublish:
        final id = (params! as Map)['id'] as String;
        final index = artifacts.indexWhere((item) => item.id == id);
        artifacts[index] = copyWithPublished(
          artifacts[index],
          published: false,
        );
        return null;
      default:
        throw StateError('Unhandled method: $method');
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets(
    'artifacts tab creates, previews, comments, versions, exports and publishes',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final connection = _ArtifactsConnection();
      final controller = WorkbenchController(
        connection: connection,
        locateDaemon: () async => _endpoint,
        pickProject: () async => null,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        AthenaApp(home: AthenaWorkbenchPage(controller: controller)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('打开右侧面板'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('panel-tab-artifacts')),
      );
      await tester.tap(find.byKey(const ValueKey('panel-tab-artifacts')));
      await tester.pumpAndSettle();
      expect(find.text('还没有 Artifacts'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('artifact-new-toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('artifact-title')),
        '季度汇报',
      );
      await tester.tap(find.byKey(const ValueKey('artifact-kind-slides')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('artifact-content')),
        '# 概览\n- 收入增长\n- 成本下降\n\n# 下一步\n- 扩大试点',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('artifact-create')));
      await tester.tap(find.byKey(const ValueKey('artifact-create')));
      await tester.pumpAndSettle();

      expect(connection.artifacts, hasLength(1));
      expect(connection.artifacts.single.kind, ArtifactKind.slides);
      final content = connection.artifacts.single.current.content;
      expect((content['slides']! as List), hasLength(2));
      expect(find.text('季度汇报'), findsWidgets);
      expect(find.text('第 1 页'), findsOneWidget);
      expect(find.text('概览'), findsOneWidget);
      expect(find.text('第 2 页'), findsOneWidget);
      expect(find.text('下一步'), findsOneWidget);

      // 点击第二页设置评论锚点并添加、解决评论。
      await tester.ensureVisible(
        find.byKey(const ValueKey('artifact-slide-1')),
      );
      await tester.tap(find.byKey(const ValueKey('artifact-slide-1')));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('artifact-comment-anchor')),
            )
            .controller!
            .text,
        'slide-2',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('artifact-comment-text')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('artifact-comment-text')),
        '补充数据',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('artifact-comment-add')),
      );
      await tester.tap(find.byKey(const ValueKey('artifact-comment-add')));
      await tester.pumpAndSettle();
      expect(find.textContaining('[slide-2] v1：补充数据'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('artifact-comment-resolve-c-1')),
      );
      await tester.tap(
        find.byKey(const ValueKey('artifact-comment-resolve-c-1')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('（已解决）'), findsOneWidget);

      // 保存新版本。
      await tester.ensureVisible(
        find.byKey(const ValueKey('artifact-edit-content')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('artifact-edit-content')),
        '# 概览\n- 收入增长',
      );
      await tester.enterText(
        find.byKey(const ValueKey('artifact-edit-note')),
        '精简',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('artifact-save')));
      await tester.tap(find.byKey(const ValueKey('artifact-save')));
      await tester.pumpAndSettle();
      expect(connection.artifacts.single.currentVersion, 2);
      expect(connection.artifacts.single.current.note, '精简');
      expect(find.textContaining('v2'), findsWidgets);

      // 还原旧版本。
      await tester.ensureVisible(
        find.byKey(const ValueKey('artifact-revert-1')),
      );
      await tester.tap(find.byKey(const ValueKey('artifact-revert-1')));
      await tester.pumpAndSettle();
      expect(connection.artifacts.single.currentVersion, 3);

      // 导出 PPTX。
      await tester.ensureVisible(find.byKey(const ValueKey('artifact-export')));
      await tester.tap(find.byKey(const ValueKey('artifact-export')));
      await tester.pumpAndSettle();
      expect(find.textContaining('/tmp/export/季度汇报-v1.pptx'), findsOneWidget);

      // 发布与取消发布。
      await tester.ensureVisible(
        find.byKey(const ValueKey('artifact-publish')),
      );
      await tester.tap(find.byKey(const ValueKey('artifact-publish')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('已发布：http://127.0.0.1:4567/p/a-1'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('artifact-unpublish')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('artifact-unpublish')),
      );
      await tester.tap(find.byKey(const ValueKey('artifact-unpublish')));
      await tester.pumpAndSettle();
      expect(connection.artifacts.single.publishedVersion, isNull);

      // 删除制品。
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('artifact-delete-a-1')),
        -300,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('artifact-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.byKey(const ValueKey('artifact-delete-a-1')));
      await tester.pumpAndSettle();
      expect(connection.artifacts, isEmpty);
      expect(find.text('还没有 Artifacts'), findsOneWidget);
    },
  );
}
