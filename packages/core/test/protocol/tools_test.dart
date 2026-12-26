import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

void main() {
  test('round-trips built-in tools contract types', () {
    final page = BrowserPage.fromJson(
      const BrowserPage(
        url: 'http://example.test/',
        title: '首页',
        text: '欢迎',
        links: [BrowserLink(text: '下一页', url: 'http://example.test/next')],
        canGoBack: true,
      ).toJson(),
    );
    expect(page.title, '首页');
    expect(page.links.single.text, '下一页');
    expect(page.canGoBack, isTrue);

    final navigate = BrowserNavigateParams.fromJson(
      const BrowserNavigateParams(url: 'http://example.test/').toJson(),
    );
    expect(navigate.url, 'http://example.test/');
    final click = BrowserClickParams.fromJson(
      const BrowserClickParams(target: '0').toJson(),
    );
    expect(click.target, '0');

    final tool = BuiltinToolInfo.fromJson(
      const BuiltinToolInfo(
        id: 'browser',
        name: '内置浏览器',
        description: '浏览页面',
        available: true,
      ).toJson(),
    );
    expect(tool.available, isTrue);

    final device = DeviceInfo.fromJson(
      const DeviceInfo(
        id: 'dev-1',
        name: 'iPhone',
        platform: 'ios',
        state: 'Booted',
      ).toJson(),
    );
    expect(device.platform, 'ios');

    final shot = ComputerScreenshotResult.fromJson(
      const ComputerScreenshotResult(path: '/tmp/a.png').toJson(),
    );
    expect(shot.path, '/tmp/a.png');
  });
}
