import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

/// 内置浏览器错误。
class BrowserException implements Exception {
  const BrowserException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 轻量内置浏览器：抓取 http/https 页面，提取标题、正文与链接，支持点击与后退。
///
/// 不执行 JavaScript；用于 Agent 通过内置工具完成页面浏览与链接点击流程。
class BrowserSession {
  BrowserSession({HttpClient? client}) : _client = client ?? HttpClient();

  final HttpClient _client;
  final List<BrowserPage> _history = [];
  int _index = -1;

  BrowserPage? get current => _index >= 0 ? _history[_index] : null;

  List<BrowserPage> get history => List.unmodifiable(_history);

  Future<BrowserPage> navigate(String rawUrl) async {
    final url = _normalizeUrl(rawUrl);
    final uri = Uri.parse(url);
    final HttpClientResponse response;
    try {
      final request = await _client.getUrl(uri);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'AthenaNativeBrowser/0.1',
      );
      response = await request.close().timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw BrowserException('打开页面超时：$url');
    } on Object catch (error) {
      throw BrowserException('无法打开页面：$url（$error）');
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      bytes.addAll(chunk);
      if (bytes.length > 2 * 1024 * 1024) break;
    }
    final html = utf8.decode(bytes, allowMalformed: true);
    var baseUri = uri;
    if (response.redirects.isNotEmpty) {
      baseUri = uri.resolve(response.redirects.last.location.toString());
    }
    final page = _parseHtml(html, baseUri, statusCode: response.statusCode);
    if (_index < _history.length - 1) {
      _history.removeRange(_index + 1, _history.length);
    }
    _history.add(page);
    _index = _history.length - 1;
    return snapshot();
  }

  /// 点击链接：[target] 可以是链接序号（从 0 开始）、链接文本或 URL。
  Future<BrowserPage> click(String target) async {
    final page = snapshot();
    final trimmed = target.trim();
    if (trimmed.isEmpty) {
      throw const BrowserException('点击目标不能为空');
    }
    BrowserLink? link;
    final index = int.tryParse(trimmed);
    if (index != null && index >= 0 && index < page.links.length) {
      link = page.links[index];
    } else {
      final lower = trimmed.toLowerCase();
      for (final candidate in page.links) {
        if (candidate.text.toLowerCase() == lower ||
            candidate.url.toLowerCase() == lower) {
          link = candidate;
          break;
        }
      }
      link ??= page.links
          .where(
            (candidate) =>
                candidate.text.toLowerCase().contains(lower) ||
                candidate.url.toLowerCase().contains(lower),
          )
          .firstOrNull;
    }
    if (link == null) {
      throw BrowserException('找不到链接：$trimmed（当前页面有 ${page.links.length} 个链接）');
    }
    return navigate(link.url);
  }

  BrowserPage back() {
    if (_index <= 0) {
      throw const BrowserException('没有可返回的页面');
    }
    _index -= 1;
    return _history[_index];
  }

  BrowserPage snapshot() {
    final page = current;
    if (page == null) {
      throw const BrowserException('还没有打开页面');
    }
    return BrowserPage(
      url: page.url,
      title: page.title,
      text: page.text,
      links: page.links,
      canGoBack: _index > 0,
    );
  }

  void dispose() {
    _client.close(force: true);
  }

  String _normalizeUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const BrowserException('URL 不能为空');
    }
    if (!trimmed.contains('://')) trimmed = 'https://$trimmed';
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw BrowserException('无效的 URL：$raw');
    }
    return uri.toString();
  }

  BrowserPage _parseHtml(String html, Uri baseUri, {required int statusCode}) {
    final titleMatch = RegExp(
      r'<title[^>]*>([\s\S]*?)</title>',
      caseSensitive: false,
    ).firstMatch(html);
    final title = _cleanText(titleMatch?.group(1) ?? '');

    final links = <BrowserLink>[];
    final linkPattern = RegExp(
      r'''<a\s+[^>]*href\s*=\s*(?:"([^"]*)"|'([^']*)')[^>]*>([\s\S]*?)</a>''',
      caseSensitive: false,
    );
    for (final match in linkPattern.allMatches(html)) {
      final href = (match.group(1) ?? match.group(2) ?? '').trim();
      if (href.isEmpty ||
          href.startsWith('#') ||
          href.toLowerCase().startsWith('javascript:')) {
        continue;
      }
      final Uri resolved;
      try {
        resolved = baseUri.resolve(href);
      } on FormatException {
        continue;
      }
      if (resolved.scheme != 'http' && resolved.scheme != 'https') continue;
      final text = _cleanText(match.group(3) ?? '');
      links.add(
        BrowserLink(text: text.isEmpty ? href : text, url: resolved.toString()),
      );
      if (links.length >= 100) break;
    }

    final body = html
        .replaceAll(
          RegExp(
            r'<(script|style|noscript)[^>]*>[\s\S]*?</\1>',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(
            r'</?(p|div|section|article|header|footer|main|li|ul|ol|tr|h[1-6]|table)[^>]*>',
            caseSensitive: false,
          ),
          '\n',
        );
    final text = _cleanText(body, preserveLines: true);
    final truncated = text.length > 4000 ? '${text.substring(0, 4000)}…' : text;
    return BrowserPage(
      url: baseUri.toString(),
      title: title.isEmpty
          ? (statusCode >= 400 ? 'HTTP $statusCode' : baseUri.host)
          : title,
      text: truncated,
      links: links,
      canGoBack: _index > 0,
    );
  }

  String _cleanText(String raw, {bool preserveLines = false}) {
    var text = raw
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
          final code = int.tryParse(m.group(1)!);
          return code == null ? m.group(0)! : String.fromCharCode(code);
        });
    if (preserveLines) {
      final lines = text
          .split('\n')
          .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
          .where((line) => line.isNotEmpty)
          .toList();
      return lines.join('\n');
    }
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
