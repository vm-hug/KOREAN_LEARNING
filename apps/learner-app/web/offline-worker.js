const cacheName = 'hoc-han-static-v1';
const scope = new URL(self.registration.scope);
const essential = ['', 'flutter_bootstrap.js', 'main.dart.js', 'sqlite3.wasm', 'drift_worker.js'];

function isStatic(request) {
  if (request.method !== 'GET') return false;
  const url = new URL(request.url);
  if (url.origin === 'https://www.gstatic.com') {
    return /^\/(firebasejs\/[^/]+\/firebase-[^/]+\.js|flutter-canvaskit\/[^/]+\/(chromium\/)?canvaskit\.(js|wasm))$/.test(url.pathname);
  }
  if (url.origin !== scope.origin || !url.pathname.startsWith(scope.pathname)) return false;
  const path = url.pathname.slice(scope.pathname.length);
  return essential.includes(path) || path === 'index.html' ||
    /^(assets|canvaskit|icons)\//.test(path) ||
    /^(manifest\.json|favicon\.png|flutter\.js)$/.test(path);
}

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(cacheName);
    await Promise.allSettled(essential.map(path =>
      cache.add(new Request(new URL(path, scope), {cache: 'reload'}))));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) {
      if (key.startsWith('hoc-han-static-') && key !== cacheName) await caches.delete(key);
    }
    await self.clients.claim();
  })());
});

async function load(request) {
  const cache = await caches.open(cacheName);
  try {
    const response = await fetch(request);
    if (response.ok || response.type === 'opaque') {
      await cache.put(request, response.clone()).catch(() => {});
    }
    return response;
  } catch (error) {
    const saved = await cache.match(request);
    if (saved) return saved;
    if (request.mode === 'navigate') {
      const start = await cache.match(new URL('', scope));
      if (start) return start;
    }
    throw error;
  }
}

self.addEventListener('fetch', (event) => {
  if (isStatic(event.request)) event.respondWith(load(event.request));
});

self.addEventListener('message', (event) => {
  if (!Array.isArray(event.data?.staticResources)) return;
  event.waitUntil((async () => {
    const cache = await caches.open(cacheName);
    await Promise.allSettled(event.data.staticResources.slice(0, 150).map(async (value) => {
      const request = new Request(value, {mode: 'cors', credentials: 'omit'});
      if (isStatic(request) && !await cache.match(request)) await cache.add(request);
    }));
  })());
});
