/* مسار التوصيل — Service Worker: يعمل التطبيق بدون إنترنت بعد أول فتح */
const SHELL = 'dgps-shell-v1';
const RUNTIME = 'dgps-rt-v1';
const SHELL_FILES = ['./', 'index.html', 'style.css', 'app.js', 'util.js', 'manifest.webmanifest', 'icons/icon-192.png', 'icons/icon-512.png'];
const CACHEABLE_HOSTS = ['unpkg.com', 'tiles.openfreemap.org', 'server.arcgisonline.com', 'tile.openstreetmap.org'];
const MAX_RUNTIME_ENTRIES = 800;

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(SHELL).then((c) => c.addAll(SHELL_FILES)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== SHELL && k !== RUNTIME).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

async function trim(cache) {
  const keys = await cache.keys();
  if (keys.length > MAX_RUNTIME_ENTRIES) await Promise.all(keys.slice(0, keys.length - MAX_RUNTIME_ENTRIES).map((k) => cache.delete(k)));
}

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);

  // ملفات التطبيق: الشبكة أولاً (لتصل التحديثات فوراً) ثم الذاكرة عند انقطاع الإنترنت
  if (url.origin === self.location.origin) {
    e.respondWith(
      fetch(req)
        .then((res) => {
          if (res.ok) {
            const copy = res.clone();
            caches.open(SHELL).then((c) => c.put(req, copy));
          }
          return res;
        })
        .catch(() => caches.match(req).then((r) => r || caches.match('index.html')))
    );
    return;
  }

  // المكتبة وبلاطات الخريطة: من الذاكرة فوراً مع التحديث في الخلفية (تعمل المناطق التي زرتها بدون إنترنت)
  if (CACHEABLE_HOSTS.includes(url.hostname)) {
    e.respondWith(
      caches.open(RUNTIME).then(async (cache) => {
        const hit = await cache.match(req);
        const net = fetch(req)
          .then((res) => {
            if (res.ok) {
              cache.put(req, res.clone()).then(() => trim(cache));
            }
            return res;
          })
          .catch(() => hit);
        return hit || net;
      })
    );
  }
  // أي طلب آخر (مثل خدمة الطرق OSRM) يمر مباشرة للشبكة
});
