/* مركز القيادة — Service Worker: الواجهة تعمل بدون إنترنت بعد أول فتح، وبلاطات الخريطة تُخزَّن للمناطق التي زرتها */
const SHELL = 'dist-owner-shell-v3';
const RUNTIME = 'dist-owner-rt-v1';
const FILES = ['./', 'index.html', 'css/app.css', 'manifest.webmanifest', 'icons/icon-192.png', 'icons/icon-512.png',
  'js/app.js', 'js/cloud.js', 'js/cloud-config.js', 'js/util.js', 'js/icons.js', 'js/geo.js', 'js/route.js', 'js/store.js', 'js/seed.js', 'js/sim.js', 'js/map.js', 'js/nav.js', 'js/ui.js', 'js/common.js',
  'views/workers.js', 'views/cloudui.js', 'views/zones.js', 'views/shops.js', 'views/products.js', 'views/inventory.js', 'views/sales.js', 'views/reports.js', 'views/plan.js', 'views/misc.js', 'views/replay.js'];
const HOSTS = ['unpkg.com', 'cdn.jsdelivr.net', 'tiles.openfreemap.org', 'server.arcgisonline.com', 'tile.openstreetmap.org', 'fonts.googleapis.com', 'fonts.gstatic.com', 's3.amazonaws.com'];
const MAX_RT = 1200;

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(SHELL).then((c) => Promise.all(FILES.map((f) => c.add(f).catch(() => null)))).then(() => self.skipWaiting()));
});
self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== SHELL && k !== RUNTIME && k.startsWith('dist-owner')).map((k) => caches.delete(k)))).then(() => self.clients.claim()));
});
async function trim(cache) { const ks = await cache.keys(); if (ks.length > MAX_RT) await Promise.all(ks.slice(0, ks.length - MAX_RT).map((k) => cache.delete(k))); }

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  // ملفات التطبيق: الشبكة أولًا ثم الذاكرة (لتصل التحديثات فورًا)
  if (url.origin === self.location.origin) {
    e.respondWith(fetch(req).then((res) => { if (res.ok) { const cp = res.clone(); caches.open(SHELL).then((c) => c.put(req, cp)); } return res; }).catch(() => caches.match(req).then((r) => r || caches.match('index.html'))));
    return;
  }
  // المكتبات والبلاطات والخطوط وحدود البلديات: من الذاكرة فورًا مع تحديث بالخلفية
  if (HOSTS.includes(url.hostname)) {
    e.respondWith(caches.open(RUNTIME).then(async (cache) => {
      const hit = await cache.match(req);
      const net = fetch(req).then((res) => { if (res && (res.ok || res.type === 'opaque')) { cache.put(req, res.clone()); trim(cache); } return res; }).catch(() => hit);
      return hit || net;
    }));
  }
});
