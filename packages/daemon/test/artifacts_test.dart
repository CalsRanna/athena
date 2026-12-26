import 'dart:io';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';
import 'package:athena_daemon/athena_daemon.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late ArtifactStore store;
  var now = 1767225600000;

  ArtifactStore createStore() => ArtifactStore(
    storePath: '${tempDir.path}/artifacts.json',
    exportDir: '${tempDir.path}/exports',
    publishedDir: '${tempDir.path}/published',
    now: () => now,
  );

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('athena-artifacts-');
    now = 1767225600000;
    store = createStore();
    await store.load();
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('creates, versions, reverts, persists and deletes artifacts', () async {
    final created = await store.create(
      const ArtifactCreateParams(
        title: '产品介绍',
        kind: ArtifactKind.slides,
        content: {
          'slides': [
            {
              'title': '第一页',
              'bullets': ['要点一'],
            },
          ],
        },
        note: '初稿',
      ),
    );
    expect(created.id, startsWith('a-'));
    expect(created.currentVersion, 1);
    expect(created.versions.single.note, '初稿');

    now += 1000;
    final updated = await store.update(
      ArtifactUpdateParams(
        id: created.id,
        content: const {
          'slides': [
            {
              'title': '第一页',
              'bullets': ['要点一', '要点二'],
            },
          ],
        },
        note: '补充要点',
      ),
    );
    expect(updated.currentVersion, 2);
    expect(updated.versions, hasLength(2));

    final reverted = await store.revert(
      ArtifactRevertParams(id: created.id, version: 1),
    );
    expect(reverted.currentVersion, 3);
    expect(reverted.current.note, '还原到版本 1');
    expect(reverted.current.content, created.current.content);

    final reloaded = createStore();
    await reloaded.load();
    expect(reloaded.list().single.currentVersion, 3);

    await expectLater(
      store.revert(ArtifactRevertParams(id: created.id, version: 99)),
      throwsA(isA<HostException>()),
    );
    await expectLater(
      store.create(
        const ArtifactCreateParams(
          title: ' ',
          kind: ArtifactKind.web,
          content: {},
        ),
      ),
      throwsA(isA<HostException>()),
    );

    await store.delete(created.id);
    expect(store.list(), isEmpty);
    await expectLater(store.delete(created.id), throwsA(isA<HostException>()));
  });

  test('anchors and resolves comments on an artifact', () async {
    final artifact = await store.create(
      const ArtifactCreateParams(
        title: '文档',
        kind: ArtifactKind.document,
        content: {'markdown': '# 标题\n\n正文'},
      ),
    );
    final comment = await store.addComment(
      ArtifactCommentAddParams(
        artifactId: artifact.id,
        anchor: 'slide-1',
        text: '这里需要补充数据',
      ),
    );
    expect(comment.version, 1);
    expect(comment.anchor, 'slide-1');
    expect(comment.resolved, isFalse);

    final listed = store.comments(artifact.id);
    expect(listed, hasLength(1));

    final resolved = await store.resolveComment(
      ArtifactCommentResolveParams(
        artifactId: artifact.id,
        commentId: comment.id,
      ),
    );
    expect(resolved.resolved, isTrue);

    final reloaded = createStore();
    await reloaded.load();
    expect(reloaded.comments(artifact.id).single.resolved, isTrue);

    await expectLater(
      store.addComment(
        ArtifactCommentAddParams(
          artifactId: artifact.id,
          anchor: '',
          text: 'x',
        ),
      ),
      throwsA(isA<HostException>()),
    );
    await expectLater(
      store.resolveComment(
        ArtifactCommentResolveParams(
          artifactId: artifact.id,
          commentId: 'missing',
        ),
      ),
      throwsA(isA<HostException>()),
    );
  });
}
