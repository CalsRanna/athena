import 'dart:io';

import 'package:athena_desktop/src/daemon_locator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds the repo root from a deeply nested app bundle path', () async {
    final temp = await Directory.systemTemp.createTemp('athena-locator-test-');
    addTearDown(() => temp.delete(recursive: true));

    final root = Directory('${temp.path}/repo');
    await File('${root.path}/pubspec.yaml').create(recursive: true);
    final daemon = File('${root.path}/packages/daemon/bin/athena_daemon.dart');
    await daemon.create(recursive: true);
    final bundleDir = Directory(
      '${root.path}/apps/desktop/build/macos/Build/Products/Debug/'
      'Athena.app/Contents/MacOS',
    );
    await bundleDir.create(recursive: true);

    expect(DaemonLocator.findRepoRootFrom(bundleDir), root.path);
    expect(DaemonLocator.findRepoRootFrom(root), root.path);
    expect(DaemonLocator.findRepoRootFrom(temp), isNull);
  });
}
