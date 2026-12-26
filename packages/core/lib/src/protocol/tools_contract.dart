/// 内置工具契约：浏览器、设备、computer use 与远程桌面。
library;

import 'json.dart';

/// 内置工具目录项。
class BuiltinToolInfo {
  const BuiltinToolInfo({
    required this.id,
    required this.name,
    required this.description,
    required this.available,
  });

  factory BuiltinToolInfo.fromJson(JsonMap json) => BuiltinToolInfo(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    description: jsonString(json, 'description'),
    available: jsonBool(json, 'available'),
  );

  final String id;
  final String name;
  final String description;
  final bool available;

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'available': available,
  };
}

/// 页面上的一个链接。
class BrowserLink {
  const BrowserLink({required this.text, required this.url});

  factory BrowserLink.fromJson(JsonMap json) =>
      BrowserLink(text: jsonString(json, 'text'), url: jsonString(json, 'url'));

  final String text;
  final String url;

  JsonMap toJson() => {'text': text, 'url': url};
}

/// 内置浏览器的当前页面快照。
class BrowserPage {
  const BrowserPage({
    required this.url,
    required this.title,
    required this.text,
    required this.links,
    required this.canGoBack,
  });

  factory BrowserPage.fromJson(JsonMap json) => BrowserPage(
    url: jsonString(json, 'url'),
    title: jsonString(json, 'title'),
    text: jsonString(json, 'text'),
    links: [
      for (final item in jsonListOrNull(json, 'links') ?? const [])
        BrowserLink.fromJson(jsonValueMap(item, r'$.links[]')),
    ],
    canGoBack: json['canGoBack'] == true,
  );

  final String url;
  final String title;
  final String text;
  final List<BrowserLink> links;
  final bool canGoBack;

  JsonMap toJson() => {
    'url': url,
    'title': title,
    'text': text,
    if (links.isNotEmpty) 'links': links.map((link) => link.toJson()).toList(),
    if (canGoBack) 'canGoBack': true,
  };
}

/// `browser.navigate` 参数。
class BrowserNavigateParams {
  const BrowserNavigateParams({required this.url});

  factory BrowserNavigateParams.fromJson(JsonMap json) =>
      BrowserNavigateParams(url: jsonString(json, 'url'));

  final String url;

  JsonMap toJson() => {'url': url};
}

/// `browser.click` 参数：链接序号（从 0 开始）、链接文本或 URL。
class BrowserClickParams {
  const BrowserClickParams({required this.target});

  factory BrowserClickParams.fromJson(JsonMap json) =>
      BrowserClickParams(target: jsonString(json, 'target'));

  final String target;

  JsonMap toJson() => {'target': target};
}

/// 一台可用设备。
class DeviceInfo {
  const DeviceInfo({
    required this.id,
    required this.name,
    required this.platform,
    required this.state,
  });

  factory DeviceInfo.fromJson(JsonMap json) => DeviceInfo(
    id: jsonString(json, 'id'),
    name: jsonString(json, 'name'),
    platform: jsonString(json, 'platform'),
    state: jsonString(json, 'state'),
  );

  final String id;
  final String name;

  /// ios / android。
  final String platform;
  final String state;

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'platform': platform,
    'state': state,
  };
}

/// `computer.screenshot` 结果。
class ComputerScreenshotResult {
  const ComputerScreenshotResult({required this.path});

  factory ComputerScreenshotResult.fromJson(JsonMap json) =>
      ComputerScreenshotResult(path: jsonString(json, 'path'));

  final String path;

  JsonMap toJson() => {'path': path};
}
