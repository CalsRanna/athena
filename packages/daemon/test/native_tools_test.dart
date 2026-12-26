import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';
import 'package:athena_daemon/athena_daemon.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer server;
  late String baseUrl;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (request.uri.path == '/') {
        request.response.headers.contentType = ContentType.html;
        request.response.write(
          '<html><head><title>首页</title></head><body>'
          '<h1>欢迎来到首页</h1><a href="/next">下一页</a></body></html>',
        );
      } else if (request.uri.path == '/next') {
        request.response.headers.contentType = ContentType.html;
        request.response.write(
          '<html><head><title>第二页</title></head><body>'
          '你点击了下一页 <a href="/">回到首页</a></body></html>',
        );
      } else {
        request.response.statusCode = 404;
        request.response.write('<title>404</title>not found');
      }
      await request.response.close();
    });
    baseUrl = 'http://127.0.0.1:${server.port}';
  });

  tearDown(() => server.close(force: true));

  test('browser navigates, clicks a link and goes back', () async {
    final browser = BrowserSession();
    addTearDown(browser.dispose);

    final home = await browser.navigate('$baseUrl/');
    expect(home.title, '首页');
    expect(home.text, contains('欢迎来到首页'));
    expect(home.links.single.text, '下一页');
    expect(home.links.single.url, '$baseUrl/next');
    expect(home.canGoBack, isFalse);

    final next = await browser.click('下一页');
    expect(next.title, '第二页');
    expect(next.url, '$baseUrl/next');
    expect(next.text, contains('你点击了下一页'));
    expect(next.canGoBack, isTrue);

    final back = browser.back();
    expect(back.title, '首页');

    final byIndex = await browser.click('0');
    expect(byIndex.title, '第二页');

    await expectLater(
      browser.click('不存在的链接'),
      throwsA(isA<BrowserException>()),
    );
    await expectLater(
      browser.navigate('/relative'),
      throwsA(isA<BrowserException>()),
    );
  });

  test('MCP server exposes browser tools and performs a click flow', () async {
    final browser = BrowserSession();
    addTearDown(browser.dispose);
    final mcp = McpToolServer(browser: browser);

    final init = jsonDecode(
      (await mcp.handleLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'initialize',
          'params': <String, Object?>{},
        }),
      ))!,
    ) as Map<String, Object?>;
    expect((init['result']! as Map)['protocolVersion'], '2024-11-05');

    expect(
      await mcp.handleLine(
        jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
      ),
      isNull,
    );

    final list = jsonDecode(
      (await mcp.handleLine(
        jsonEncode({'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'}),
      ))!,
    ) as Map<String, Object?>;
    final tools = ((list['result']! as Map)['tools']! as List)
        .map((item) => (item as Map)['name'])
        .toList();
    expect(
      tools,
      containsAll([
        'browser_navigate',
        'browser_click',
        'browser_back',
        'browser_snapshot',
      ]),
    );

    final navigate = jsonDecode(
      (await mcp.handleLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 3,
          'method': 'tools/call',
          'params': {
            'name': 'browser_navigate',
            'arguments': {'url': '$baseUrl/'},
          },
        }),
      ))!,
    ) as Map<String, Object?>;
    final navText =
        ((((navigate['result']! as Map)['content']! as List).single
                as Map)['text'])
            as String;
    expect(navText, contains('首页'));

    final click = jsonDecode(
      (await mcp.handleLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 4,
          'method': 'tools/call',
          'params': {
            'name': 'browser_click',
            'arguments': {'target': '下一页'},
          },
        }),
      ))!,
    ) as Map<String, Object?>;
    final clickText =
        ((((click['result']! as Map)['content']! as List).single
                as Map)['text'])
            as String;
    expect(clickText, contains('第二页'));

    final failed = jsonDecode(
      (await mcp.handleLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 5,
          'method': 'tools/call',
          'params': {
            'name': 'browser_click',
            'arguments': {'target': '不存在'},
          },
        }),
      ))!,
    ) as Map<String, Object?>;
    expect((failed['result']! as Map)['isError'], isTrue);
  });

  test('device and computer tools parse command output', () async {
    Future<ProcessResult> fakeRun(String executable, List<String> args) async {
      if (executable == 'adb') {
        return ProcessResult(
          0,
          0,
          'List of devices attached\nemulator-5554\tdevice\n',
          '',
        );
      }
      if (executable == 'xcrun') {
        return ProcessResult(
          0,
          0,
          jsonEncode({
            'devices': {
              'com.apple.CoreSimulator.SimRuntime.iOS-18': [
                {'udid': 'SIM-1', 'name': 'iPhone 16', 'state': 'Booted'},
              ],
            },
          }),
          '',
        );
      }
      if (executable == 'screencapture') {
        File(args.last).writeAsBytesSync([1, 2, 3]);
        return ProcessResult(0, 0, '', '');
      }
      return ProcessResult(0, 1, '', 'not found');
    }

    final devices = await DeviceTools(run: fakeRun).listDevices();
    expect(devices.map((device) => device.platform), contains('android'));
    if (Platform.isMacOS) {
      expect(devices.any((device) => device.name == 'iPhone 16'), isTrue);
    }

    if (Platform.isMacOS) {
      final dir = await Directory.systemTemp.createTemp('athena-shot-');
      addTearDown(() => dir.delete(recursive: true));
      final path = await ComputerTools(
        run: fakeRun,
        outputDir: dir.path,
      ).screenshot();
      expect(path, endsWith('.png'));
      expect(await File(path).exists(), isTrue);
    }
  });

  test('daemon RPC drives the built-in browser', () async {
    final temp = await Directory.systemTemp.createTemp('athena-tools-');
    addTearDown(() => temp.delete(recursive: true));
    final daemon = await DaemonServer.start(
      token: 'tools-token',
      routineStorePath: '${temp.path}/routines.json',
      workflowStorePath: '${temp.path}/workflows.json',
      artifactStorePath: '${temp.path}/artifacts.json',
      artifactExportDir: '${temp.path}/exports',
      artifactPublishedDir: '${temp.path}/published',
      extensionsDir: '${temp.path}/extensions',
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
      switch (message) {
        case PortResponse(:final id, :final result):
          pending.remove(id)?.complete(result);
        case PortErrorResponse(:final id, :final error):
          pending.remove(id)?.completeError(error);
        case PortEvent():
          break;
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

    final toolsRaw = await request(HostMethods.toolsList, const {});
    final tools = [
      for (final item in jsonValueList(toolsRaw, r'$'))
        BuiltinToolInfo.fromJson(jsonValueMap(item, r'$[]')),
    ];
    expect(tools.map((tool) => tool.id), contains('browser'));

    final pageRaw = await request(
      HostMethods.browserNavigate,
      BrowserNavigateParams(url: '$baseUrl/').toJson(),
    );
    final page = BrowserPage.fromJson(jsonValueMap(pageRaw, r'$.browser'));
    expect(page.title, '首页');

    final clickedRaw = await request(
      HostMethods.browserClick,
      const BrowserClickParams(target: '0').toJson(),
    );
    final clicked = BrowserPage.fromJson(
      jsonValueMap(clickedRaw, r'$.browser'),
    );
    expect(clicked.title, '第二页');

    final backRaw = await request(HostMethods.browserBack, const {});
    expect(
      BrowserPage.fromJson(jsonValueMap(backRaw, r'$.browser')).title,
      '首页',
    );

    final devicesRaw = await request(HostMethods.devicesList, const {});
    expect(jsonValueList(devicesRaw, r'$'), isA<List<Object?>>());
  });
}
