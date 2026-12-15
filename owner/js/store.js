/* مخزن البيانات — يعمل محليًا الآن (localStorage). واجهته نفسها ستُربط لاحقًا بقاعدة بيانات سحابية (نسخة العمال). */
import { uid, hav, dayKey, dayStart, sum, round2, clamp, hhmm, ago } from './util.js';
import { communeAt, state as geo } from './geo.js';

const KEY = 'dist.v1';
const TKEY = 'dist.tracks.v1';
export const WORKER_COLORS = ['#8B5CF6', '#EC4899', '#3B82F6', '#14B8A6', '#F59E0B', '#22D3EE', '#A3E635', '#F472B6'];

const defaults = () => ({
  v: 1,
  settings: {
    owner: 'المالك', currency: 'دج', mapStyle: 'night', buildings3d: true, terrain: false, fx: true, voice: false,
    sim: true, simSpeed: 1, staleMin: 10, idleMin: 15, debtLimit: 20000, mapLang: 'ar', colors: {}, hidden: {},
    extrude: false, showLabels: true, depot: null, demo: false, demoDismissed: false,
    business: { name: '', phone: '', address: '', footer: '' }, workerPriceEdit: true,
  },
  workers: [], shops: [], products: [], vans: {}, moves: [], sales: [], payments: [], tasks: {}, live: {},
});

let S = defaults();
let T = {}; // tracks[workerId][day] = [[t(sec),lat,lng,kmh,acc],...]
let tracksDirty = false;
const subs = {};
let saveTimer = null;

export const on = (evt, fn) => { (subs[evt] = subs[evt] || []).push(fn); return () => { subs[evt] = subs[evt].filter((f) => f !== fn); }; };
const emit = (evt, arg) => (subs[evt] || []).slice().forEach((f) => { try { f(arg); } catch (e) { console.error(e); } });

export const get = () => S;
export const settings = () => S.settings;

/** نقطة دخول الربط السحابي: يعدّل الحالة والمسارات ثم يحفظ ويُعلِم الواجهة */
export function cloudBatch(fn, scope = 'cloud') {
  const r = fn(S, T);
  tracksDirty = true;
  changed(scope);
  return r;
}
export function emitLive(workerId) { emit('live', { workerId, fix: S.live[workerId] }); }

/* ---------- حفظ وتحميل ---------- */
export function load() {
  try {
    const raw = localStorage.getItem(KEY);
    if (raw) {
      const d = JSON.parse(raw);
      S = Object.assign(defaults(), d);
      S.settings = Object.assign(defaults().settings, d.settings || {});
    }
  } catch (e) { S = defaults(); }
  try { const t = localStorage.getItem(TKEY); if (t) T = JSON.parse(t); } catch (e) { T = {}; }
  prune();
}

function persist() {
  try { localStorage.setItem(KEY, JSON.stringify(S)); } catch (e) { emit('error', 'تعذّر الحفظ: مساحة المتصفح ممتلئة'); }
  if (tracksDirty) {
    try { localStorage.setItem(TKEY, JSON.stringify(T)); tracksDirty = false; } catch (e) { emit('error', 'تعذّر حفظ المسارات: المساحة ممتلئة'); }
  }
}
export function save() { clearTimeout(saveTimer); saveTimer = setTimeout(persist, 700); }
export const flush = () => { clearTimeout(saveTimer); persist(); };
function changed(scope) { save(); emit('change', scope); }

function prune() {
  const keep = dayKey(Date.now() - 45 * 86400000);
  for (const w in T) for (const d in T[w]) if (d < keep) { delete T[w][d]; tracksDirty = true; }
}

export function exportJSON() { return JSON.stringify({ app: 'dist-owner', exported: new Date().toISOString(), data: S, tracks: T }); }
export function importJSON(text) {
  const j = JSON.parse(text);
  if (!j || j.app !== 'dist-owner' || !j.data) throw new Error('ملف غير صالح');
  S = Object.assign(defaults(), j.data);
  S.settings = Object.assign(defaults().settings, j.data.settings || {});
  T = j.tracks || {};
  tracksDirty = true;
  flush();
  emit('change', 'all');
}
export function resetAll() { S = defaults(); T = {}; tracksDirty = true; flush(); emit('change', 'all'); }
export function removeDemo() {
  const demoW = new Set(S.workers.filter((w) => w.demo).map((w) => w.id));
  const demoS = new Set(S.shops.filter((x) => x.demo).map((x) => x.id));
  S.workers = S.workers.filter((w) => !w.demo);
  S.shops = S.shops.filter((x) => !x.demo);
  S.products = S.products.filter((p) => !p.demo);
  S.sales = S.sales.filter((s) => !demoW.has(s.workerId) && !demoS.has(s.shopId));
  S.payments = S.payments.filter((p) => !demoW.has(p.workerId) && !demoS.has(p.shopId));
  demoW.forEach((id) => { delete S.vans[id]; delete S.live[id]; delete T[id]; });
  S.moves = S.moves.filter((m) => !demoW.has(m.workerId));
  for (const d in S.tasks) for (const w of demoW) delete S.tasks[d][w];
  S.settings.demo = false; S.settings.demoDismissed = true;
  tracksDirty = true; flush(); emit('change', 'all');
}
export function updateSettings(p) { Object.assign(S.settings, p); changed('settings'); }

/* ---------- العمال ---------- */
export const worker = (id) => S.workers.find((w) => w.id === id);
export function addWorker(w) {
  const o = { id: uid('w'), name: 'عامل ' + (S.workers.length + 1), phone: '', color: WORKER_COLORS[S.workers.length % WORKER_COLORS.length], communes: [], products: [], target: 0, active: true, vehicle: '', notes: '', ...w };
  S.workers.push(o); S.vans[o.id] = S.vans[o.id] || {}; changed('workers'); return o;
}
export function updateWorker(id, p) { const w = worker(id); if (w) { Object.assign(w, p); changed('workers'); } return w; }
export function delWorker(id) {
  S.workers = S.workers.filter((w) => w.id !== id);
  delete S.vans[id]; delete S.live[id]; delete T[id]; tracksDirty = true;
  changed('workers');
}

/* ---------- العملاء (المحلات) ---------- */
export const shop = (id) => S.shops.find((s) => s.id === id);
export function addShop(s) {
  const c = communeAt(s.lng, s.lat);
  const o = { id: uid('s'), name: 'محل جديد', owner: '', phone: '', address: '', notes: '', priceOverrides: {}, opening: 0, ...s, commune: s.commune || (c ? c.id : '') };
  S.shops.push(o); changed('shops'); return o;
}
export function updateShop(id, p) {
  const s = shop(id); if (!s) return null;
  Object.assign(s, p);
  if (('lat' in p || 'lng' in p) && !('commune' in p)) { const c = communeAt(s.lng, s.lat); s.commune = c ? c.id : ''; }
  changed('shops'); return s;
}
export function delShop(id) { S.shops = S.shops.filter((s) => s.id !== id); changed('shops'); }
/** يعيد حساب بلدية كل محل بعد تحميل الحدود */
export function recomputeCommunes() {
  let n = 0;
  for (const s of S.shops) { const c = communeAt(s.lng, s.lat); const id = c ? c.id : ''; if (s.commune !== id) { s.commune = id; n++; } }
  if (n) changed('shops');
  return n;
}

/* ---------- المنتجات والمخزون ---------- */
export const product = (id) => S.products.find((p) => p.id === id);
export function addProduct(p) {
  const o = { id: uid('p'), name: 'منتج جديد', unit: 'قطعة', price: 0, cost: 0, stock: 0, min: 0, cat: '', ...p };
  S.products.push(o); changed('products'); return o;
}
export function updateProduct(id, p) { const x = product(id); if (x) { Object.assign(x, p); changed('products'); } return x; }
export function delProduct(id) { S.products = S.products.filter((p) => p.id !== id); changed('products'); }
export const effectivePrice = (shopId, pid) => {
  const s = shop(shopId); const p = product(pid);
  if (s && s.priceOverrides && s.priceOverrides[pid] != null && s.priceOverrides[pid] !== '') return +s.priceOverrides[pid];
  return p ? +p.price : 0;
};
const logMove = (type, pid, qty, workerId, note) => S.moves.push({ id: uid('m'), ts: Date.now(), type, pid, qty, workerId: workerId || '', note: note || '' });

export function receiveStock(pid, qty, note) { const p = product(pid); if (!p) return; p.stock = round2((+p.stock || 0) + qty); logMove('receive', pid, qty, '', note); changed('inventory'); }
export function adjustStock(pid, newQty, note) { const p = product(pid); if (!p) return; const d = newQty - (+p.stock || 0); p.stock = newQty; logMove('adjust', pid, d, '', note); changed('inventory'); }
/** تحميل من المستودع إلى سيارة العامل (qty موجب) أو إرجاع (qty سالب) */
export function loadVan(workerId, pid, qty) {
  const p = product(pid); if (!p || !qty) return false;
  const van = (S.vans[workerId] = S.vans[workerId] || {});
  if (qty > 0 && (+p.stock || 0) < qty) return false;
  if (qty < 0 && (+van[pid] || 0) < -qty) return false;
  p.stock = round2((+p.stock || 0) - qty);
  van[pid] = round2((+van[pid] || 0) + qty);
  if (van[pid] === 0) delete van[pid];
  logMove(qty > 0 ? 'load' : 'return', pid, Math.abs(qty), workerId);
  changed('inventory'); return true;
}
export const vanOf = (wid) => S.vans[wid] || {};

/* ---------- المبيعات والتحصيل ---------- */
export function recordSale({ workerId, shopId, lines, paid, ts = Date.now(), lat, lng, note = '' }) {
  const sh = shop(shopId);
  const full = lines.filter((l) => l.qty > 0).map((l) => {
    const p = product(l.pid);
    return { pid: l.pid, qty: +l.qty, price: +l.price, list: l.list != null ? +l.list : effectivePrice(shopId, l.pid), cost: p ? +p.cost : 0 };
  });
  if (!full.length) return null;
  const total = round2(sum(full, (l) => l.qty * l.price));
  const sale = { id: uid('t'), ts, workerId, shopId, commune: sh ? sh.commune : '', lines: full, total, paid: clamp(paid == null ? total : +paid, 0, total * 5), lat: lat != null ? lat : sh ? sh.lat : null, lng: lng != null ? lng : sh ? sh.lng : null, note };
  S.sales.push(sale);
  if (workerId && S.vans[workerId]) for (const l of full) { const v = S.vans[workerId]; v[l.pid] = round2((+v[l.pid] || 0) - l.qty); if (v[l.pid] <= 0) delete v[l.pid]; }
  changed('sales'); return sale;
}
export function delSale(id) {
  const i = S.sales.findIndex((s) => s.id === id); if (i < 0) return;
  const s = S.sales[i];
  if (s.workerId && S.vans[s.workerId]) for (const l of s.lines) S.vans[s.workerId][l.pid] = round2((+S.vans[s.workerId][l.pid] || 0) + l.qty);
  S.sales.splice(i, 1); changed('sales');
}
export function recordPayment({ workerId, shopId, amount, ts = Date.now(), lat, lng, note = '' }) {
  if (!(amount > 0)) return null;
  const sh = shop(shopId);
  const p = { id: uid('c'), ts, workerId: workerId || '', shopId, amount: +amount, lat: lat != null ? lat : sh ? sh.lat : null, lng: lng != null ? lng : sh ? sh.lng : null, note };
  S.payments.push(p); changed('payments'); return p;
}
export function delPayment(id) { S.payments = S.payments.filter((p) => p.id !== id); changed('payments'); }

export function shopBalance(shopId) {
  const s = shop(shopId);
  let b = s ? +s.opening || 0 : 0;
  for (const t of S.sales) if (t.shopId === shopId) b += t.total - t.paid;
  for (const p of S.payments) if (p.shopId === shopId) b -= p.amount;
  return round2(b);
}
export function balances() {
  const m = {};
  for (const s of S.shops) m[s.id] = +s.opening || 0;
  for (const t of S.sales) if (t.shopId in m) m[t.shopId] += t.total - t.paid;
  for (const p of S.payments) if (p.shopId in m) m[p.shopId] -= p.amount;
  for (const k in m) m[k] = round2(m[k]);
  return m;
}

/** فلترة المبيعات: {from,to (مفاتيح أيام), workerId, communeId, shopId, pid} */
export function salesFor(f = {}) {
  const a = f.from ? dayStart(f.from) : 0;
  const b = f.to ? dayStart(f.to) + 86400000 : Infinity;
  return S.sales.filter((t) => t.ts >= a && t.ts < b && (!f.workerId || t.workerId === f.workerId) && (!f.communeId || t.commune === f.communeId) && (!f.shopId || t.shopId === f.shopId) && (!f.pid || t.lines.some((l) => l.pid === f.pid))).sort((x, y) => y.ts - x.ts);
}
export function paymentsFor(f = {}) {
  const a = f.from ? dayStart(f.from) : 0;
  const b = f.to ? dayStart(f.to) + 86400000 : Infinity;
  return S.payments.filter((p) => p.ts >= a && p.ts < b && (!f.workerId || p.workerId === f.workerId) && (!f.shopId || p.shopId === f.shopId)).sort((x, y) => y.ts - x.ts);
}
export const saleProfit = (t) => round2(sum(t.lines, (l) => l.qty * (l.price - l.cost)));
export const saleVariance = (t) => round2(sum(t.lines, (l) => l.qty * (l.price - l.list)));

export function totals(sales, pays = []) {
  const total = sum(sales, (t) => t.total);
  const paid = sum(sales, (t) => t.paid);
  const profit = sum(sales, saleProfit);
  const variance = sum(sales, saleVariance);
  const units = sum(sales, (t) => sum(t.lines, (l) => l.qty));
  const collected = sum(pays, (p) => p.amount);
  return { total: round2(total), paid: round2(paid), debt: round2(total - paid), profit: round2(profit), variance: round2(variance), count: sales.length, units, collected: round2(collected), cash: round2(paid + collected), shops: new Set(sales.map((t) => t.shopId)).size };
}

/* ---------- المواقع والمسارات ---------- */
export const liveOf = (wid) => S.live[wid] || null;

/** يستقبل قراءة موقع من عامل (من المحاكي الآن، ومن تطبيق العامل لاحقًا) */
export function pushFix(workerId, fix) {
  const ts = fix.ts || Date.now();
  const prev = S.live[workerId];
  S.live[workerId] = { ts, lat: fix.lat, lng: fix.lng, speed: fix.speed || 0, heading: fix.heading != null ? fix.heading : prev ? prev.heading : null, acc: fix.acc || 8, state: fix.state || '' };
  const d = dayKey(ts);
  const tr = ((T[workerId] = T[workerId] || {})[d] = T[workerId][d] || []);
  const last = tr[tr.length - 1];
  const moved = last ? hav({ lat: last[1], lng: last[2] }, fix) : Infinity;
  if (!last || moved >= 12 || ts / 1000 - last[0] >= 20) {
    tr.push([Math.round(ts / 1000), +fix.lat.toFixed(5), +fix.lng.toFixed(5), Math.round((fix.speed || 0) * 3.6), Math.round(fix.acc || 8)]);
    tracksDirty = true;
  }
  save();
  emit('live', { workerId, fix: S.live[workerId] });
}
export const trackOf = (wid, day) => (T[wid] && T[wid][day]) || [];
export const setTrack = (wid, day, pts) => { (T[wid] = T[wid] || {})[day] = pts; tracksDirty = true; };
export function trackDistance(pts) {
  let d = 0;
  for (let i = 1; i < pts.length; i++) { const s = hav({ lat: pts[i - 1][1], lng: pts[i - 1][2] }, { lat: pts[i][1], lng: pts[i][2] }); if (s < 3000) d += s; }
  return d;
}
/** توقفات: بقاء ضمن نصف قطر radius م لمدة لا تقل عن minSec ثانية */
export function detectStops(pts, { minSec = 120, radius = 45 } = {}) {
  const stops = [];
  let i = 0;
  while (i < pts.length) {
    let j = i + 1;
    let cx = pts[i][1], cy = pts[i][2], n = 1;
    while (j < pts.length && hav({ lat: cx / n, lng: cy / n }, { lat: pts[j][1], lng: pts[j][2] }) <= radius) { cx += pts[j][1]; cy += pts[j][2]; n++; j++; }
    const dur = pts[j - 1][0] - pts[i][0];
    if (dur >= minSec) { stops.push({ from: pts[i][0] * 1000, to: pts[j - 1][0] * 1000, dur, lat: cx / n, lng: cy / n, i, j: j - 1 }); i = j; } else i++;
  }
  return stops;
}

/* ---------- خطة اليوم ---------- */
export const tasksOf = (day, wid) => (S.tasks[day] && S.tasks[day][wid]) || [];
export function setTasks(day, wid, list) { (S.tasks[day] = S.tasks[day] || {})[wid] = list; changed('tasks'); }
export function addTask(day, wid, shopId) {
  const l = tasksOf(day, wid).slice();
  if (l.some((t) => t.shopId === shopId)) return;
  l.push({ id: uid('k'), shopId, status: 'todo', note: '' });
  setTasks(day, wid, l);
}
export function setTaskStatus(day, wid, taskId, status) {
  const l = tasksOf(day, wid).map((t) => (t.id === taskId ? { ...t, status } : t));
  setTasks(day, wid, l);
}

/* ---------- إحصاءات ---------- */
export function workerDay(wid, day) {
  const sales = salesFor({ from: day, to: day, workerId: wid });
  const pays = paymentsFor({ from: day, to: day, workerId: wid });
  const tr = trackOf(wid, day);
  const tk = tasksOf(day, wid);
  return { ...totals(sales, pays), km: trackDistance(tr) / 1000, points: tr.length, tasks: tk.length, tasksDone: tk.filter((t) => t.status === 'done').length, first: tr.length ? tr[0][0] * 1000 : 0, last: tr.length ? tr[tr.length - 1][0] * 1000 : 0 };
}
export function communeDay(cid, from, to) {
  const sales = salesFor({ from, to, communeId: cid });
  return { ...totals(sales), shops: S.shops.filter((s) => s.commune === cid).length };
}
export const isOnline = (wid, now = Date.now()) => { const l = S.live[wid]; return !!l && now - l.ts < S.settings.staleMin * 60000; };

/* ---------- التنبيهات ---------- */
export function computeAlerts(now = Date.now()) {
  const out = [];
  const st = S.settings;
  const today = dayKey(now);
  for (const w of S.workers) {
    if (!w.active) continue;
    const l = S.live[w.id];
    if (!l) { out.push({ id: 'nolive' + w.id, sev: 'info', kind: 'offline', wid: w.id, title: w.name + ' — لا توجد بيانات موقع', sub: 'لم يُرسل أي موقع بعد' }); continue; }
    if (now - l.ts > st.staleMin * 60000) out.push({ id: 'off' + w.id, sev: 'danger', kind: 'offline', wid: w.id, title: w.name + ' غير متصل', sub: 'آخر تحديث ' + ago(l.ts, now) + ' — ' + hhmm(l.ts) });
    else {
      const tr = trackOf(w.id, today);
      if (tr.length > 2) {
        const lastT = tr[tr.length - 1][0] * 1000;
        let k = tr.length - 1;
        while (k > 0 && hav({ lat: tr[k][1], lng: tr[k][2] }, l) < 40) k--;
        const still = lastT - tr[k][0] * 1000;
        const nearShop = S.shops.some((s) => hav(s, l) < 70);
        if (still > st.idleMin * 60000 && !nearShop) out.push({ id: 'idle' + w.id, sev: 'warn', kind: 'idle', wid: w.id, title: w.name + ' متوقف خارج المحلات', sub: 'منذ ' + Math.round(still / 60000) + ' د في نفس المكان' });
      }
      if (w.communes.length && geo.list.length) {
        const c = communeAt(l.lng, l.lat);
        if (c && !w.communes.includes(c.id)) out.push({ id: 'zone' + w.id, sev: 'warn', kind: 'zone', wid: w.id, title: w.name + ' خارج مناطقه', sub: 'موجود الآن في بلدية ' + c.ar });
      }
    }
    const van = S.vans[w.id] || {};
    const low = S.products.filter((p) => (!w.products.length || w.products.includes(p.id)) && van[p.id] != null && van[p.id] <= Math.max(3, p.min / 10));
    if (low.length) out.push({ id: 'van' + w.id, sev: 'warn', kind: 'stock', wid: w.id, title: 'مخزون سيارة ' + w.name + ' منخفض', sub: low.slice(0, 3).map((p) => p.name + ' (' + van[p.id] + ')').join('، ') });
  }
  const low = S.products.filter((p) => p.min > 0 && (+p.stock || 0) <= p.min);
  if (low.length) out.push({ id: 'wh', sev: 'warn', kind: 'stock', title: 'مخزون المستودع منخفض', sub: low.slice(0, 4).map((p) => p.name + ' (' + p.stock + ')').join('، ') + (low.length > 4 ? ' …' : '') });
  const bal = balances();
  const over = S.shops.filter((s) => bal[s.id] > st.debtLimit).sort((a, b) => bal[b.id] - bal[a.id]);
  for (const s of over.slice(0, 5)) out.push({ id: 'debt' + s.id, sev: 'warn', kind: 'debt', shopId: s.id, title: 'دين مرتفع: ' + s.name, sub: Math.round(bal[s.id]).toLocaleString('en-US') + ' ' + st.currency });
  const dayAgo = now - 86400000;
  const cheap = S.sales.filter((t) => t.ts > dayAgo && t.lines.some((l) => l.list > 0 && l.price < l.list * 0.9));
  for (const t of cheap.slice(-3)) { const sh = shop(t.shopId); const w = worker(t.workerId); out.push({ id: 'pv' + t.id, sev: 'info', kind: 'price', saleId: t.id, title: 'بيع بسعر أقل من القائمة', sub: (w ? w.name : '') + ' — ' + (sh ? sh.name : '') }); }
  const order = { danger: 0, warn: 1, info: 2 };
  return out.sort((a, b) => order[a.sev] - order[b.sev]);
}

export const todayKey = () => dayKey();
