import 'dart:async';
import 'dart:io';

import 'package:athena_remote_host/athena_remote_host.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help') || args.contains('-h')) {
    _usage();
    return;
  }
  final options = _parseOptions(args);
  final host = options['host'] ?? '0.0.0.0';
  final port = int.tryParse(options['port'] ?? '') ?? 4570;
  final token = options['token'] ?? '';
  final relay = RelayServer(host: host, port: port, token: token);
  await relay.start();
  stdout.writeln(
    'athena_relay listening on http://${host == '0.0.0.0' ? '127.0.0.1' : host}:${relay.boundPort}',
  );
  stdout.writeln('web client: /client');
  final stop = Completer<void>();
  Future<void> shutdown() async {
    if (stop.isCompleted) return;
    await relay.close();
    stop.complete();
  }

  final subscriptions = <StreamSubscription<ProcessSignal>>[
    ProcessSignal.sigint.watch().listen((_) => unawaited(shutdown())),
    if (!Platform.isWindows)
      ProcessSignal.sigterm.watch().listen((_) => unawaited(shutdown())),
  ];
  await stop.future;
  for (final subscription in subscriptions) {
    await subscription.cancel();
  }
}

Map<String, String> _parseOptions(List<String> args) {
  final options = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (!arg.startsWith('--')) continue;
    final equals = arg.indexOf('=');
    if (equals > 0) {
      options[arg.substring(2, equals)] = arg.substring(equals + 1);
    } else if (i + 1 < args.length && !args[i + 1].startsWith('--')) {
      options[arg.substring(2)] = args[++i];
    } else {
      options[arg.substring(2)] = 'true';
    }
  }
  return options;
}

void _usage() {
  stdout.writeln('''athena_relay — Athena 自建中继服务器

usage:
  athena_relay serve [--host 0.0.0.0] [--port 4570] [--token <token>]
''');
}
