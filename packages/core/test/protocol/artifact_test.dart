import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

void main() {
  test('round-trips artifacts, comments, export and publish results', () {
    const version = ArtifactVersion(
      version: 1,
      content: {
        'slides': [
          {
            'title': '第一页',
            'bullets': ['要点'],
          },
        ],
      },
      note: '初稿',
      createdAt: 1,
    );
    final artifact = Artifact.fromJson(
      const Artifact(
        id: 'a-1',
        title: '季度汇报',
        kind: ArtifactKind.slides,
        currentVersion: 1,
        versions: [version],
        createdAt: 1,
        updatedAt: 2,
        publishedVersion: 1,
        publishedAt: 3,
      ).toJson(),
    );
    expect(artifact.kind, ArtifactKind.slides);
    expect(artifact.current.note, '初稿');
    expect(artifact.published, isTrue);

    final comment = ArtifactComment.fromJson(
      const ArtifactComment(
        id: 'c-1',
        artifactId: 'a-1',
        version: 1,
        anchor: 'slide-1',
        text: '补充数据',
        resolved: false,
        createdAt: 4,
      ).toJson(),
    );
    expect(comment.anchor, 'slide-1');

    final create = ArtifactCreateParams.fromJson(
      const ArtifactCreateParams(
        title: '文档',
        kind: ArtifactKind.document,
        content: {'markdown': '# hi'},
      ).toJson(),
    );
    expect(create.kind, ArtifactKind.document);

    final exportResult = ArtifactExportResult.fromJson(
      const ArtifactExportResult(
        format: 'pptx',
        fileName: 'a.pptx',
        path: '/tmp/a.pptx',
        sizeBytes: 10,
      ).toJson(),
    );
    expect(exportResult.sizeBytes, 10);

    final publishResult = ArtifactPublishResult.fromJson(
      const ArtifactPublishResult(
        url: 'http://127.0.0.1:4567/p/a-1',
        version: 1,
        publishedAt: 2,
      ).toJson(),
    );
    expect(publishResult.url, endsWith('/p/a-1'));
  });
}
