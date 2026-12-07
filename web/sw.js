// Service worker MSC: membuat aplikasi bisa di-install dan tampilannya tetap terbuka saat sinyal jelek.
// Data (Supabase) TIDAK pernah disimpan di cache: selalu diambil langsung dari server.
const VERSI = 'msc-v2';
const INTI = ['./', './config.js', './manifest.webmanifest', './ml/model_keluhan.json',
  './icons/icon-192.png', './icons/icon-512.png', './icons/maskable-512.png', './icons/apple-touch-icon.png'];

self.addEventListener('install', e => {
  // pustaka Supabase ikut disimpan sejak awal; kalau CDN sedang gagal, install tetap jalan
  const LIB = 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.112.3';
  e.waitUntil(caches.open(VERSI)
    .then(c => c.addAll(INTI).then(() => c.add(LIB).catch(() => {})))
    .then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys()
    .then(keys => Promise.all(keys.filter(k => k !== VERSI).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const req = e.request, url = new URL(req.url);
  if (req.method !== 'GET') return;                       // simpan/ubah data selalu lewat jaringan
  if (url.hostname.endsWith('supabase.co')) return;        // data & login: jangan disentuh
  const pustaka = ['cdn.jsdelivr.net', 'unpkg.com', 'fonts.googleapis.com', 'fonts.gstatic.com'].includes(url.hostname);
  if (url.origin !== location.origin && !pustaka) return;
  if (pustaka || url.pathname.includes('/icons/')) {
    // pustaka berversi & ikon: ambil dari cache dulu
    e.respondWith(caches.match(req).then(hit => hit || fetch(req).then(res => {
      if (res.ok) { const copy = res.clone(); caches.open(VERSI).then(c => c.put(req, copy)); }
      return res;
    })));
    return;
  }
  // halaman & config: jaringan dulu supaya versi terbaru langsung terpakai, cache kalau offline
  e.respondWith(fetch(req).then(res => {
    if (res.ok) { const copy = res.clone(); caches.open(VERSI).then(c => c.put(req, copy)); }
    return res;
  }).catch(() => caches.match(req).then(hit => hit || caches.match('./'))));
});
