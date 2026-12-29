// Offline cache: app shell + map tiles (cache-first for tiles)
const SHELL = 'map-shell-v3';
const TILES = 'map-tiles-v1';
self.addEventListener('install', e => {
  e.waitUntil(caches.open(SHELL).then(c => c.addAll(['./', 'index.html', 'manifest.json'])).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => e.waitUntil(
  caches.keys()
    .then(keys => Promise.all(keys.filter(k => k.startsWith('map-shell-') && k !== SHELL).map(k => caches.delete(k))))
    .then(() => self.clients.claim())
));
self.addEventListener('fetch', e => {
  const url = e.request.url;
  const isTile = url.includes('basemap.nationalmap.gov') || url.includes('tile.openstreetmap.org') || url.includes('server.arcgisonline.com');
  if (isTile) {
    e.respondWith(caches.open(TILES).then(async cache => {
      const hit = await cache.match(e.request);
      if (hit) return hit;
      const res = await fetch(e.request);
      cache.put(e.request, res.clone());
      return res;
    }));
  } else {
    e.respondWith(fetch(e.request).catch(() => caches.match(e.request)));
  }
});
