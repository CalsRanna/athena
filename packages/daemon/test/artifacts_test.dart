import 'dart:convert';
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

  test('exports slides as PPTX and documents as DOCX', () async {
    final slides = await store.create(
      const ArtifactCreateParams(
        title: '季度汇报',
        kind: ArtifactKind.slides,
        content: {
          'slides': [
            {
              'title': '概览',
              'bullets': ['收入增长', '成本下降'],
              'notes': '口头补充',
            },
            {
              'title': '下一步',
              'bullets': ['扩大试点'],
            },
          ],
        },
      ),
    );

    final pptx = await store.export(
      ArtifactExportParams(id: slides.id, format: 'pptx'),
    );
    expect(pptx.fileName, '季度汇报-v1.pptx');
    expect(pptx.sizeBytes, greaterThan(1000));
    final bytes = await File(pptx.path).readAsBytes();
    expect(bytes.sublist(0, 2), [0x50, 0x4B]);
    final asText = String.fromCharCodes(bytes);
    expect(asText, contains('ppt/presentation.xml'));
    expect(asText, contains('ppt/slides/slide2.xml'));
    expect(asText, contains('[Content_Types].xml'));

    final htmlExport = await store.export(
      ArtifactExportParams(id: slides.id, format: 'html'),
    );
    final html = await File(htmlExport.path).readAsString();
    expect(html, contains('<section class="slide"><h1>概览</h1>'));
    expect(html, contains('<li>收入增长</li>'));

    final document = await store.create(
      const ArtifactCreateParams(
        title: '说明文档',
        kind: ArtifactKind.document,
        content: {'markdown': '# 标题\n\n正文\n- 条目'},
      ),
    );
    final docx = await store.export(
      ArtifactExportParams(id: document.id, format: 'docx'),
    );
    expect(docx.fileName, '说明文档-v1.docx');
    final docxText = utf8.decode(
      await File(docx.path).readAsBytes(),
      allowMalformed: true,
    );
    expect(docxText, contains('word/document.xml'));
    expect(docxText, contains('标题'));

    await expectLater(
      store.export(ArtifactExportParams(id: document.id, format: 'pptx')),
      throwsA(isA<HostException>()),
    );
    await expectLater(
      store.export(
        ArtifactExportParams(id: slides.id, version: 9, format: 'pptx'),
      ),
      throwsA(isA<HostException>()),
    );
  });

  test('publishes and unpublishes static HTML', () async {
    final artifact = await store.create(
      const ArtifactCreateParams(
        title: '发布页',
        kind: ArtifactKind.web,
        content: {'html': '<html><body><h1>Hello</h1></body></html>'},
      ),
    );
    final published = await store.publish(
      ArtifactPublishParams(id: artifact.id),
    );
    expect(published.url, '/p/${artifact.id}');
    expect(published.version, 1);
    expect(store.get(artifact.id).published, isTrue);
    final html = await store.publishedHtml(artifact.id);
    expect(html, contains('<h1>Hello</h1>'));

    final updated = await store.update(
      ArtifactUpdateParams(
        id: artifact.id,
        content: const {'html': '<html><body><h1>Changed</h1></body></html>'},
      ),
    );
    expect(updated.published, isFalse);
    expect(await store.publishedHtml(artifact.id), contains('Hello'));

    await store.unpublish(artifact.id);
    expect(store.get(artifact.id).publishedVersion, isNull);
    expect(await store.publishedHtml(artifact.id), isNull);
    expect(await store.publishedHtml('../etc/passwd'), isNull);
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
