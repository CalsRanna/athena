import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';
import 'package:athena_daemon/athena_daemon.dart';
import 'package:test/test.dart';

void main() {
  test('checks an update feed file over RPC', () async {
    final temp = await Directory.systemTemp.createTemp('athena-update-');
    addTearDown(() => temp.delete(recursive: true));
    final feedPath = '${temp.path}/update_feed.json';
    await File(feedPath).writeAsString(
      jsonEncode({
        'version': '9.9.9',
        'notes': '重要更新',
        'url': 'https://example.com/download',
      }),
    );
    final daemon = await DaemonServer.start(
      token: 'update-token',
      updateFeedPath: feedPath,
      routineStorePath: '${temp.path}/routines.json',
      workflowStorePath: '${temp.path}/workflows.json',
      artifactStorePath: '${temp.path}/artifacts.json',
      artifactExportDir: '${temp.path}/exports',
      artifactPublishedDir: '${temp.path}/published',
      extensionsDir: '${temp.path}/extensions',
      sshTargetsPath: '${temp.path}/ssh_targets.json',
      reportsDir: '${temp.path}/reports',
    );
    addTearDown(daemon.close);
    final socket = await WebSocket.connect(
      daemon.wsUri.toString(),
      headers: {'Authorization': 'Bearer ${daemon.token}'},
    );
    addTearDown(socket.close);
    final pending = <int, Completer<Object?>>{};
    socket.listen((data) {
      final message = FromPortMessage.decode(jsonDecode(data! as String));
      if (message is PortResponse) {
        pending.remove(message.id)?.complete(message.result);
      }
    });
    Future<Object?> check(int id) {
      final completer = Completer<Object?>();
      pending[id] = completer;
      socket.add(
        jsonEncode(
          PortRequest(
            id: id,
            method: HostMethods.updateCheck,
            params: const {},
          ).toJson(),
        ),
      );
      return completer.future.timeout(const Duration(seconds: 3));
    }

    final raw = await check(1);
    final status = UpdateStatus.fromJson(jsonValueMap(raw, r'$'));
    expect(status.currentVersion, athenaVersion);
    expect(status.latestVersion, '9.9.9');
    expect(status.available, isTrue);
    expect(status.notes, '重要更新');
    expect(status.error, isNull);

    await File(feedPath).writeAsString(jsonEncode({'version': athenaVersion}));
    final second = await check(2);
    expect(
      UpdateStatus.fromJson(jsonValueMap(second, r'$')).available,
      isFalse,
    );
  });
}
