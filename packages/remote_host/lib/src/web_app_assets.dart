/// Web 审批客户端的 PWA 静态资源（manifest、service worker、图标）。
library;

const String remoteWebManifest = r'''{
  "name": "Athena 远程审批",
  "short_name": "Athena",
  "description": "扫描桌面端二维码，通过加密通道审批 Athena 会话权限。",
  "start_url": "/",
  "scope": "/",
  "display": "standalone",
  "orientation": "portrait",
  "background_color": "#0d1117",
  "theme_color": "#0d1117",
  "icons": [
    {
      "src": "/icon.svg",
      "sizes": "any",
      "type": "image/svg+xml",
      "purpose": "any maskable"
    }
  ]
}''';

const String remoteServiceWorker = r'''const CACHE = 'athena-remote-v1';
const ASSETS = ['/', '/manifest.webmanifest', '/icon.svg'];
self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(CACHE).then((cache) => cache.addAll(ASSETS)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', (event) => {
  event.waitUntil(caches.keys().then((keys) =>
    Promise.all(keys.filter((key) => key !== CACHE).map((key) => caches.delete(key)))
  ).then(() => self.clients.claim()));
});
self.addEventListener('fetch', (event) => {
  if (event.request.method !== 'GET') return;
  event.respondWith(
    fetch(event.request).then((response) => {
      const copy = response.clone();
      caches.open(CACHE).then((cache) => cache.put(event.request, copy)).catch(() => {});
      return response;
    }).catch(() => caches.match(event.request))
  );
});
''';

const String remoteIconSvg =
    r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
<rect width="512" height="512" rx="104" fill="#0d1117"/>
<circle cx="256" cy="256" r="150" fill="none" stroke="#58a6ff" stroke-width="28"/>
<path d="M256 146 L346 346 H302 L282 298 H230 L210 346 H166 Z M242 262 H270 L256 222 Z" fill="#e6edf3"/>
</svg>''';

/// 按路径查找 PWA 静态资源；不是静态资源时返回 null。
({String contentType, String body})? remoteWebAssetForPath(String path) =>
    switch (path) {
      '/manifest.webmanifest' => (
        contentType: 'application/manifest+json; charset=utf-8',
        body: remoteWebManifest,
      ),
      '/sw.js' => (
        contentType: 'application/javascript; charset=utf-8',
        body: remoteServiceWorker,
      ),
      '/icon.svg' => (
        contentType: 'image/svg+xml; charset=utf-8',
        body: remoteIconSvg,
      ),
      _ => null,
    };
