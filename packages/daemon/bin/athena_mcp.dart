import 'dart:convert';
import 'dart:io';

import 'package:athena_daemon/athena_daemon.dart';

/// 以 MCP stdio 服务器方式运行内置浏览器工具，供 Agent 通过 MCP 调用。
Future<void> main() async {
  final server = McpToolServer();
  await server.runStdio(
    stdin.transform(utf8.decoder).transform(const LineSplitter()),
    stdout,
  );
}
