import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'browser.dart';

/// 以 MCP（stdio JSON-RPC）暴露内置浏览器工具的服务器。
class McpToolServer {
  McpToolServer({BrowserSession? browser})
    : _browser = browser ?? BrowserSession();

  final BrowserSession _browser;

  static const List<Map<String, Object?>> _tools = [
    {
      'name': 'browser_navigate',
      'description': '在内置浏览器中打开一个 http/https 页面，返回标题、正文与链接。',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'url': {'type': 'string', 'description': '要打开的 URL'},
        },
        'required': ['url'],
      },
    },
    {
      'name': 'browser_click',
      'description': '点击当前页面上的链接（按链接序号、文本或 URL），并返回新页面。',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'target': {'type': 'string', 'description': '链接序号、文本或 URL'},
        },
        'required': ['target'],
      },
    },
    {
      'name': 'browser_back',
      'description': '返回内置浏览器的上一页。',
      'inputSchema': {'type': 'object', 'properties': <String, Object?>{}},
    },
    {
      'name': 'browser_snapshot',
      'description': '读取内置浏览器当前页面的标题、正文与链接。',
      'inputSchema': {'type': 'object', 'properties': <String, Object?>{}},
    },
  ];

  /// 处理一行 JSON-RPC 消息；通知类消息返回 null。
  Future<String?> handleLine(String line) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      return _error(null, -32700, 'Parse error');
    }
    if (decoded is! Map) return _error(null, -32600, 'Invalid Request');
    final message = decoded.cast<String, Object?>();
    final id = message['id'];
    final method = message['method'];
    final params = message['params'] is Map
        ? (message['params']! as Map).cast<String, Object?>()
        : const <String, Object?>{};
    if (method is! String) return _error(id, -32600, 'Invalid Request');
    if (method.startsWith('notifications/')) return null;
    switch (method) {
      case 'initialize':
        return _result(id, {
          'protocolVersion': '2024-11-05',
          'capabilities': {'tools': <String, Object?>{}},
          'serverInfo': {'name': 'athena-native-tools', 'version': '0.1.0'},
        });
      case 'ping':
        return _result(id, const <String, Object?>{});
      case 'tools/list':
        return _result(id, {'tools': _tools});
      case 'tools/call':
        final name = params['name'];
        final rawArgs = params['arguments'];
        final args = rawArgs is Map
            ? rawArgs.cast<String, Object?>()
            : const <String, Object?>{};
        if (name is! String) return _error(id, -32602, 'Missing tool name');
        try {
          final payload = await _callTool(name, args);
          return _result(id, {
            'content': [
              {'type': 'text', 'text': jsonEncode(payload)},
            ],
            'isError': false,
          });
        } on BrowserException catch (error) {
          return _result(id, {
            'content': [
              {'type': 'text', 'text': error.message},
            ],
            'isError': true,
          });
        }
      default:
        return _error(id, -32601, 'Method not found: $method');
    }
  }

  Future<Map<String, Object?>> _callTool(
    String name,
    Map<String, Object?> args,
  ) async {
    switch (name) {
      case 'browser_navigate':
        return (await _browser.navigate('${args['url'] ?? ''}')).toJson();
      case 'browser_click':
        return (await _browser.click('${args['target'] ?? ''}')).toJson();
      case 'browser_back':
        return _browser.back().toJson();
      case 'browser_snapshot':
        return _browser.snapshot().toJson();
      default:
        throw BrowserException('未知工具：$name');
    }
  }

  Future<void> runStdio(Stream<String> input, IOSink output) async {
    await for (final line in input) {
      if (line.trim().isEmpty) continue;
      final response = await handleLine(line);
      if (response != null) {
        output.writeln(response);
        await output.flush();
      }
    }
    dispose();
  }

  void dispose() => _browser.dispose();

  String _result(Object? id, Map<String, Object?> result) =>
      jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': result});

  String _error(Object? id, int code, String message) => jsonEncode({
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  });
}
