import 'dart:async';
import 'dart:io';

import 'package:athena_core/athena_core.dart';
import 'package:athena_daemon/athena_daemon.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--version')) {
    stdout.writeln('athena_daemon $athenaVersion');
    return;
  }
  final command = args.isEmpty ? 'serve' : args.first;
  if (command != 'serve') {
    _usage();
    exitCode = 64;
    return;
  }

  final options = _parseOptions(args.skip(1));
  if (options.containsKey('help')) {
    _usage();
    return;
  }
  final host = options['host'] ?? '127.0.0.1';
  final port = int.tryParse(options['port'] ?? '') ?? 4567;
  final token = options['token'];
  final relayUrl = options['relay'];
  final relayToken = options['relay-token'];

  final server = await DaemonServer.start(
    host: host,
    port: port,
    token: token,
    relayUrl: relayUrl,
    relayToken: relayToken,
  );
  final endpoint = DaemonEndpoint(
    host: host,
    port: server.port,
    token: server.token,
    pid: pid,
  );
  await DaemonDiscovery.write(endpoint);
  stdout.writeln('athena_daemon listening on ${server.wsUri}');

  final stop = Completer<void>();
  Future<void> shutdown() async {
    if (stop.isCompleted) return;
    await server.close();
    await DaemonDiscovery.remove(pid: pid);
    if (!stop.isCompleted) stop.complete();
  }

  final signalSubscriptions = <StreamSubscription<ProcessSignal>>[
    ProcessSignal.sigint.watch().listen((_) => unawaited(shutdown())),
    if (!Platform.isWindows)
      ProcessSignal.sigterm.watch().listen((_) => unawaited(shutdown())),
  ];
  await stop.future;
  for (final subscription in signalSubscriptions) {
    await subscription.cancel();
  }
}

void _usage() {
  stdout.writeln('''athena_daemon — Athena 本地守护进程

usage:
  athena_daemon serve [--host 127.0.0.1] [--port 4567] [--token <token>]
      [--relay <http://relay-host:4570>] [--relay-token <token>]
  athena_daemon --version
''');
}

Map<String, String> _parseOptions(Iterable<String> args) {
  final options = <String, String>{};
  final list = args.toList(growable: false);
  for (var i = 0; i < list.length; i++) {
    final arg = list[i];
    if (!arg.startsWith('--')) continue;
    final equals = arg.indexOf('=');
    if (equals > 0) {
      options[arg.substring(2, equals)] = arg.substring(equals + 1);
    } else if (i + 1 < list.length && !list[i + 1].startsWith('--')) {
      options[arg.substring(2)] = list[++i];
    } else {
      options[arg.substring(2)] = 'true';
    }
  }
  return options;
}
