/* بيانات تجريبية واضحة التسمية (demo) لتجربة النظام قبل ربط العمال الحقيقيين.
   الأسعار والأسماء والمواقع هنا مولَّدة اصطناعيًا للعرض فقط وليست بيانات حقيقية. */
import { rng, hav, dayKey, dayStart, orderStops, round2, uid, sum } from './util.js';
import * as store from './store.js';
import { state as geo, randomPointIn } from './geo.js';

const PRODUCTS = [
  ['مسحوق غسيل 3 كغ', 'كيس', 650, 520, 'غسيل'], ['مسحوق غسيل 1 كغ', 'كيس', 240, 190, 'غسيل'], ['سائل جلي 750 مل', 'قارورة', 180, 130, 'مطبخ'],
  ['ماء جافيل 1 لتر', 'قارورة', 70, 50, 'تعقيم'], ['منظف أرضيات 1 لتر', 'قارورة', 260, 200, 'منزل'], ['منظف زجاج 500 مل', 'قارورة', 220, 165, 'منزل'],
  ['معطر جو 300 مل', 'علبة', 350, 260, 'منزل'], ['صابون يدين سائل 500 مل', 'قارورة', 200, 150, 'عناية'], ['مناديل ورقية', 'علبة', 120, 90, 'ورقيات'],
  ['أكياس قمامة (لفة)', 'لفة', 150, 110, 'منزل'], ['إسفنج جلي (3)', 'حزمة', 60, 40, 'مطبخ'], ['ورق تواليت (6)', 'حزمة', 240, 185, 'ورقيات'],
];
const TYPES = ['بقالة', 'سوبيرات', 'ميني ماركت', 'محل', 'تجارة', 'سوبر ماركت', 'مغازة'];
const NAMES = ['النور', 'الأمل', 'الفجر', 'السلام', 'الأمان', 'الهدى', 'الرحمة', 'البركة', 'التوفيق', 'الصفاء', 'الريان', 'الخير', 'الوفاء', 'النجاح', 'المنار', 'الياسمين', 'الفردوس', 'الأندلس', 'الواحة', 'الزهراء'];

const pick = (r, a) => a[Math.floor(r() * a.length)];

/** يولّد سطور بيع لعامل ومحل. price = سعر القائمة الفعلي (مع استثناءات الأسعار) وأحيانًا بخصم. */
export function genSale(worker, sh, ts, r, vanLimit) {
  const prods = store.get().products.filter((p) => !worker.products.length || worker.products.includes(p.id));
  const n = 2 + Math.floor(r() * 4);
  const chosen = [];
  const pool = prods.slice();
  while (chosen.length < n && pool.length) chosen.push(pool.splice(Math.floor(r() * pool.length), 1)[0]);
  const lines = chosen.map((p) => {
    const list = store.effectivePrice(sh.id, p.id);
    let qty = p.price > 400 ? 2 + Math.floor(r() * 7) : p.price > 150 ? 4 + Math.floor(r() * 13) : 6 + Math.floor(r() * 25);
    if (vanLimit) qty = Math.min(qty, Math.floor(vanLimit[p.id] || 0));
    const disc = r() < 0.12 ? 1 - (0.05 + r() * 0.07) : 1;
    return { pid: p.id, qty, price: Math.round(list * disc), list, cost: p.cost };
  }).filter((l) => l.qty > 0);
  const total = round2(sum(lines, (l) => l.qty * l.price));
  const x = r();
  const paid = x < 0.7 ? total : x < 0.9 ? Math.round((total * (0.4 + r() * 0.4)) / 10) * 10 : 0;
  return { lines, total, paid };
}

/** مسار مشي بين نقطتين بنقاط كل ~25 ث مع انعطاف "شوارع" بسيط */
function leg(a, b, t0, kmh, r, out) {
  const d = hav(a, b);
  const corner = d > 250 ? (r() < 0.5 ? { lat: a.lat, lng: b.lng } : { lat: b.lat, lng: a.lng }) : null;
  const path = corner ? [a, corner, b] : [a, b];
  const segLen = []; let tot = 0;
  for (let i = 1; i < path.length; i++) { const s = hav(path[i - 1], path[i]); segLen.push(s); tot += s; }
  const v = kmh / 3.6;
  const dur = tot / v;
  let t = t0 + 25;
  while (t < t0 + dur) {
    let along = (t - t0) * v, i = 0;
    while (i < segLen.length - 1 && along > segLen[i]) { along -= segLen[i]; i++; }
    const f = segLen[i] ? Math.min(1, along / segLen[i]) : 1;
    const p = { lat: path[i].lat + (path[i + 1].lat - path[i].lat) * f, lng: path[i].lng + (path[i + 1].lng - path[i].lng) * f };
    out.push([Math.round(t), +p.lat.toFixed(5), +p.lng.toFixed(5), Math.round(kmh * (0.8 + r() * 0.4)), 6 + Math.floor(r() * 8)]);
    t += 25;
  }
  out.push([Math.round(t0 + dur), +b.lat.toFixed(5), +b.lng.toFixed(5), 0, 7]);
  return t0 + dur;
}

export function seedDemo() {
  const S = store.get();
  if (geo.list.length < 20) return false;
  const r = rng(20261210);
  const blida = geo.list.find((c) => c.fr === 'Blida') || geo.list[0];
  S.settings.depot = { lat: blida.centroid.lat, lng: blida.centroid.lng, name: 'المستودع الرئيسي' };

  for (const [name, unit, price, cost, cat] of PRODUCTS) {
    S.products.push({ id: uid('p'), name, unit, price, cost, stock: 600 + Math.floor(r() * 900), min: 100, cat, demo: true });
  }

  const sorted = geo.list.slice().sort((a, b) => a.centroid.lng - b.centroid.lng);
  const chunks = [6, 6, 6, 7];
  let off = 0;
  const colors = store.WORKER_COLORS;
  const workers = chunks.map((n, i) => {
    const w = { id: uid('w'), name: 'العامل ' + (i + 1), phone: '', color: colors[i], communes: sorted.slice(off, off + n).map((c) => c.id), products: [], target: 60000 + i * 5000, active: true, vehicle: '', notes: '', demo: true, simulate: i < 3 };
    off += n; S.workers.push(w); S.vans[w.id] = {}; return w;
  });

  for (const c of geo.list) {
    const k = 2 + Math.floor(r() * 3);
    for (let i = 0; i < k; i++) {
      const p = randomPointIn(c, r);
      const sh = { id: uid('s'), name: pick(r, TYPES) + ' ' + pick(r, NAMES), owner: '', phone: '', address: 'بلدية ' + c.ar, notes: '', priceOverrides: {}, opening: 0, lat: +p.lat.toFixed(5), lng: +p.lng.toFixed(5), commune: c.id, demo: true };
      if (r() < 0.22) for (let q = 0; q < 3; q++) { const pr = pick(r, S.products); sh.priceOverrides[pr.id] = Math.round(pr.price * 0.95); }
      S.shops.push(sh);
    }
  }

  // تحميل السيارات
  for (const w of workers) for (const p of S.products) { const q = 60 + Math.floor(r() * 80); p.stock -= q; S.vans[w.id][p.id] = q; }

  const now = Date.now();
  const today = dayKey(now);
  const depot = S.settings.depot;
  const days = [-3, -2, -1, 0].map((n) => dayKey(now + n * 86400000));

  for (const w of workers) {
    const mine = S.shops.filter((s) => w.communes.includes(s.commune));
    for (const day of days) {
      const isToday = day === today;
      const k = Math.min(mine.length, 7 + Math.floor(r() * 4));
      const plan = orderStops(depot, mine.slice().sort(() => r() - 0.5).slice(0, k));
      let cutoff = Infinity, maxDone = k;
      let t = dayStart(day) / 1000 + 7 * 3600 + 45 * 60 + Math.floor(r() * 1200);
      if (isToday) {
        t = Math.min(t, now / 1000 - 2.5 * 3600);
        const offline = !w.simulate;
        cutoff = now / 1000 - (offline ? 26 * 60 : 4 * 60);
        maxDone = offline ? Math.min(3, k - 1) : Math.max(0, Math.min(k - 3, 5));
      }
      const track = [[Math.round(t), +depot.lat.toFixed(5), +depot.lng.toFixed(5), 0, 6]];
      let pos = { lat: depot.lat, lng: depot.lng };
      const tasks = [];
      let done = 0;
      for (const id of plan) {
        const sh = S.shops.find((x) => x.id === id);
        if (done >= maxDone) { tasks.push({ id: uid('k'), shopId: id, status: 'todo', note: '' }); continue; }
        const t1 = leg(pos, sh, t, 26 + r() * 18, r, track);
        if (t1 > cutoff) { tasks.push({ id: uid('k'), shopId: id, status: 'todo', note: '' }); done = maxDone; continue; }
        const dwell = 240 + r() * 300;
        for (let q = 60; q < dwell; q += 60) track.push([Math.round(t1 + q), +(sh.lat + (r() - 0.5) * 0.0001).toFixed(5), +(sh.lng + (r() - 0.5) * 0.0001).toFixed(5), 0, 8]);
        t = t1 + dwell; pos = { lat: sh.lat, lng: sh.lng };
        if (t > cutoff) { tasks.push({ id: uid('k'), shopId: id, status: 'todo', note: '' }); done = maxDone; track.length = Math.max(1, track.length - 1); continue; }
        const g = genSale(w, sh, t * 1000, r);
        if (g.lines.length) S.sales.push({ id: uid('t'), ts: Math.round((t - 30) * 1000), workerId: w.id, shopId: id, commune: sh.commune, lines: g.lines, total: g.total, paid: g.paid, lat: sh.lat, lng: sh.lng, note: '' });
        tasks.push({ id: uid('k'), shopId: id, status: 'done', note: '' });
        done++;
      }
      if (!isToday) { const t2 = leg(pos, depot, t, 35, r, track); t = t2; }
      else { // يبقى العامل واقفًا عند آخر محل حتى لحظة القطع ليبدو آخر تحديث منطقيًا
        const lp = track[track.length - 1]; let tt = lp[0];
        while (tt + 60 < cutoff && track.length < 6000) { tt += 60; track.push([Math.round(tt), lp[1], lp[2], 0, 8]); }
      }
      store.setTrack(w.id, day, track);
      (S.tasks[day] = S.tasks[day] || {})[w.id] = tasks;
      if (isToday) {
        const last = track[track.length - 1];
        S.live[w.id] = { ts: last[0] * 1000, lat: last[1], lng: last[2], speed: 0, heading: 0, acc: 8, state: '' };
      }
    }
  }

  // تحصيل ديون قديمة لبعض المحلات
  const bal = store.balances();
  for (const s of S.shops) if (bal[s.id] > 4000 && r() < 0.5) S.payments.push({ id: uid('c'), ts: now - 86400000 * (1 + r() * 2), workerId: '', shopId: s.id, amount: Math.round((bal[s.id] * 0.5) / 100) * 100, lat: s.lat, lng: s.lng, note: '' });

  S.settings.demo = true;
  store.flush();
  return true;
}
