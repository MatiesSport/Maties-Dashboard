// Maties Sport Security Dashboard - offline support.
// - The page itself: always fetched fresh from the internet first; the saved copy is only used without internet
//   (or when the network takes longer than 8 seconds), so "refresh to see changes" keeps working.
// - three.js (3D), fonts and icons are kept on the device. (The offline street map is inside the page itself.)
// - Live data (Supabase) and the Esri aerial photo are never stored by this file.
const V = 'v2';
const PAGE = 'ms-page-' + V, LIB = 'ms-lib-' + V;
const LIBS = [
  'https://cdn.jsdelivr.net/npm/three@0.170.0/build/three.module.min.js',
  'https://cdn.jsdelivr.net/npm/three@0.170.0/examples/jsm/controls/OrbitControls.js'
];
const HOME = new URL('./', self.location).href;

self.addEventListener('install', e => {
  e.waitUntil((async () => {
    const c = await caches.open(PAGE);
    try { await c.add(new Request(HOME, { cache: 'reload' })); } catch (err) {}
    const l = await caches.open(LIB);
    await Promise.all(LIBS.concat(['manifest.webmanifest', 'icons/icon-192.png', 'icons/icon-512.png', 'icons/apple-touch-icon.png', 'icons/favicon.png']).map(u => l.add(u).catch(() => {})));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', e => {
  e.waitUntil((async () => {
    const keep = [PAGE, LIB];
    for (const k of await caches.keys()) if (k.startsWith('ms-') && !keep.includes(k)) await caches.delete(k);
    await self.clients.claim();
  })());
});


function timeout(ms) { return new Promise((_, rej) => setTimeout(() => rej(new Error('timeout')), ms)); }

async function pageFirst(req) {
  const c = await caches.open(PAGE);
  const net = fetch(req).then(r => { if (r.ok) c.put(HOME, r.clone()); return r; });
  try { return await Promise.race([net, timeout(8000)]); }
  catch (err) {
    const hit = await c.match(HOME);
    if (hit) { net.catch(() => {}); return hit; }
    return net; // nothing saved yet: wait for the network after all
  }
}

async function cacheFirst(req, name) {
  const c = await caches.open(name);
  const hit = await c.match(req);
  if (hit) return hit;
  const r = await fetch(req);
  if (r.ok || r.type === 'opaque') c.put(req, r.clone());
  return r;
}

self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const u = new URL(req.url);
  if (u.origin === self.location.origin) {
    if (u.href.split(/[?#]/)[0] === HOME || u.href.split(/[?#]/)[0] === HOME + 'index.html') { e.respondWith(pageFirst(req)); return; }
    if (u.pathname.includes('/icons/') || u.pathname.endsWith('.webmanifest') || u.pathname.endsWith('tiles3d.min.js')) { e.respondWith(cacheFirst(req, LIB)); return; }
    return;
  }
  if ((u.hostname === 'cdn.jsdelivr.net' || u.hostname === 'unpkg.com') && u.pathname.includes('three@0.170.0')) { e.respondWith(cacheFirst(req, LIB)); return; }
  if (u.hostname === 'fonts.googleapis.com' || u.hostname === 'fonts.gstatic.com') { e.respondWith(cacheFirst(req, LIB)); return; }
  // everything else (Supabase data, Esri aerial photo, OpenStreetMap online): straight to the internet
});
