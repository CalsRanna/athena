import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';
import 'package:athena_daemon/athena_daemon.dart';
import 'package:test/test.dart';

void main() {
  test('downloads an update file to the updates directory', () async {
    final temp = await Directory.systemTemp.createTemp('athena-update-dl-');
    addTearDown(() => temp.delete(recursive: true));
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => http.close(force: true));
    http.listen((request) async {
      if (request.uri.path == '/athena.zip') {
        request.response.add([1, 2, 3, 4, 5]);
      } else {
        request.response.statusCode = 404;
      }
      await request.response.close();
    });
    final opened = <(String, List<String>)>[];
    final daemon = await DaemonServer.start(
      token: 'update-dl-token',
      updatesDir: '${temp.path}/updates',
      opener: (executable, args) async {
        opened.add((executable, args));
        return ProcessResult(0, 0, 'opened', '');
      },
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
    var nextId = 0;
    final pending = <int, Completer<Object?>>{};
    socket.listen((data) {
      final message = FromPortMessage.decode(jsonDecode(data! as String));
      if (message is PortResponse) {
        pending.remove(message.id)?.complete(message.result);
      } else if (message is PortErrorResponse) {
        pending.remove(message.id)?.completeError(message.error);
      }
    });
    Future<Object?> request(String method, Object? params) {
      final id = ++nextId;
      final completer = Completer<Object?>();
      pending[id] = completer;
      socket.add(
        jsonEncode(
          PortRequest(id: id, method: method, params: params).toJson(),
        ),
      );
      return completer.future.timeout(const Duration(seconds: 3));
    }

    final raw = await request(
      HostMethods.updateDownload,
      UpdateDownloadParams(url: 'http://127.0.0.1:${http.port}/athena.zip')
          .toJson(),
    );
    final result = UpdateDownloadResult.fromJson(
      jsonValueMap(raw, r'$.updateDownload'),
    );
    expect(result.sizeBytes, 5);
    expect(result.path, endsWith('athena.zip'));
    expect(await File(result.path).readAsBytes(), [1, 2, 3, 4, 5]);

    final applyRaw = await request(
      HostMethods.updateApply,
      UpdateApplyParams(path: result.path).toJson(),
    );
    final applied = UpdateApplyResult.fromJson(
      jsonValueMap(applyRaw, r'$.updateApply'),
    );
    expect(applied.launched, isTrue);
    expect(applied.output, 'opened');
    expect(opened.single.$2, [result.path]);

    await expectLater(
      request(
        HostMethods.updateApply,
        const UpdateApplyParams(path: '/tmp/outside.zip').toJson(),
      ),
      throwsA(
        isA<PortError>().having(
          (error) => error.code,
          'code',
          PortErrorCode.invalidParams.wireName,
        ),
      ),
    );

    await expectLater(
      request(
        HostMethods.updateDownload,
        const UpdateDownloadParams(url: 'file:///etc/passwd').toJson(),
      ),
      throwsA(
        isA<PortError>().having(
          (error) => error.code,
          'code',
          PortErrorCode.invalidParams.wireName,
        ),
      ),
    );
  });
}
