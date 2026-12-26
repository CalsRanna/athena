import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/src/daemon_client.dart';
import 'package:athena_desktop/src/daemon_locator.dart';
import 'package:athena_desktop/src/workbench_controller.dart';
import 'package:flutter_test/flutter_test.dart';

String _findRepoRoot() {
  var directory = Directory.current.absolute;
  for (var depth = 0; depth < 8; depth++) {
    final daemon = File(
      '${directory.path}${Platform.pathSeparator}packages'
      '${Platform.pathSeparator}daemon${Platform.pathSeparator}bin'
      '${Platform.pathSeparator}athena_daemon.dart',
    );
    if (daemon.existsSync()) return directory.path;
    final parent = directory.parent;
    if (parent.path == directory.path) break;
    directory = parent;
  }
  throw StateError('Repo root not found from ${Directory.current.path}');
}

void main() {
  test(
    'desktop controller streams a fake agent session from the real daemon',
    () async {
      final repoRoot = _findRepoRoot();
      final home = await Directory.systemTemp.createTemp('athena-e2e-');
      final process = await Process.start(
        'dart',
        [
          'run',
          '$repoRoot${Platform.pathSeparator}packages'
              '${Platform.pathSeparator}daemon${Platform.pathSeparator}bin'
              '${Platform.pathSeparator}athena_daemon.dart',
          'serve',
          '--port',
          '0',
        ],
        workingDirectory: repoRoot,
        environment: {...Platform.environment, 'ATHENA_HOME': home.path},
      );
      final logs = StringBuffer();
      final stdoutSubscription = process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(logs.write);
      final stderrSubscription = process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(logs.write);
      addTearDown(() async {
        process.kill(ProcessSignal.sigterm);
        try {
          await process.exitCode.timeout(const Duration(seconds: 5));
        } on TimeoutException {
          process.kill(ProcessSignal.sigkill);
        }
        await stdoutSubscription.cancel();
        await stderrSubscription.cancel();
        await home.delete(recursive: true);
      });

      final discoveryPath = '${home.path}${Platform.pathSeparator}daemon.json';
      DaemonEndpoint? endpoint;
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (DateTime.now().isBefore(deadline)) {
        endpoint = await readDaemonEndpoint(path: discoveryPath);
        if (endpoint != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      expect(endpoint, isNotNull, reason: 'daemon did not start: $logs');

      final controller = WorkbenchController(
        connection: DaemonClient(),
        locateDaemon: () async => endpoint!,
      );
      addTearDown(controller.dispose);
      await controller.start();
      expect(controller.connectionState, WorkbenchConnectionState.connected);
      expect(controller.sessions, isEmpty);
      expect(
        controller.agents.any((agent) => agent.id == 'fake' && agent.available),
        isTrue,
      );
      // 集成测试使用内置假 Agent，避免依赖本机真实 CLI 与网络。
      controller.selectAgent('fake');

      await controller.createSession();
      expect(controller.snapshot, isNotNull);
      expect(controller.snapshot!.entries, isEmpty);

      final turnDone = Completer<void>();
      void onChanged() {
        final snapshot = controller.snapshot;
        if (snapshot == null || turnDone.isCompleted) return;
        if (snapshot.session.status == SessionStatus.ready &&
            snapshot.entries.isNotEmpty &&
            snapshot.entries.last is TurnEndEntry) {
          turnDone.complete();
        }
      }

      controller.addListener(onChanged);
      await controller.sendPrompt('integration hello');
      await turnDone.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => fail('turn did not finish: $logs'),
      );

      final snapshot = controller.snapshot!;
      expect(snapshot.entries.map((entry) => entry.kind).toList(), [
        'user',
        'thought',
        'tool',
        'agent',
        'turn_end',
      ]);
      expect(snapshot.session.status, SessionStatus.ready);
      expect(snapshot.session.title, 'integration hello');
      expect(
        (snapshot.entries[3] as AgentEntry).markdown,
        contains('integration hello'),
      );
      expect(controller.sessions.single.title, 'integration hello');
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
