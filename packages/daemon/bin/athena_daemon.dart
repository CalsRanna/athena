import 'dart:io';

import 'package:athena_core/athena_core.dart';

void main(List<String> args) {
  if (args.contains('--version')) {
    stdout.writeln('athena_daemon $athenaVersion');
    return;
  }
  stdout.writeln('athena_daemon $athenaVersion');
  stdout.writeln('usage: athena_daemon [--version]');
  stdout.writeln('骨架阶段：守护进程尚未实现。');
}
