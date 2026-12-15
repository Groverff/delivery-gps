/* الربط السحابي (Supabase) — يبقى التطبيق يعمل محليًا كما هو، وهذه الوحدة تزامنه مع القاعدة:
   • رفع (المالك ← السحابة): العمال، المحلات، المنتجات، حركات المخزون، الخطط، إعدادات الوصل.
   • سحب (السحابة ← المالك): المبيعات والتحصيل من العمال، مواقعهم الحية ومساراتهم، المحلات التي أضافوها، حالة المهام، رموز الربط.
   لا يستعمل أي مكتبة خارجية: طلبات REST مباشرة. */
import * as store from './store.js';
import { communeAt } from './geo.js';
import { dayKey, addDays } from './util.js';
import { CLOUD as DEFAULT } from './cloud-config.js';

const LS_KEY = 'dist.cloud.v1';
const PAGE = 1000;
const MARGIN_MS = 3000;
const ls = typeof localStorage !== 'undefined' ? localStorage : null;

const blank = () => ({ url: '', key: '', session: null, known: {}, cur: {}, info: {}, backfilled: false, hold: {}, allowMass: false });
let C = blank();
const listeners = new Set();
let st = { state: 'off', err: '', last: 0 };
let busy = false;
let failures = 0;
let timer = null;
let pushTimer = null;
let started = false;

/* ---------- حالة محفوظة ---------- */
function loadState() {
  let d = null;
  try { d = ls && JSON.parse(ls.getItem(LS_KEY) || 'null'); } catch (e) { d = null; }
  C = Object.assign(blank(), d || {});
  if (!C.url && DEFAULT.url) C.url = DEFAULT.url;
  if (!C.key && DEFAULT.key) C.key = DEFAULT.key;
}
function saveState() { try { ls && ls.setItem(LS_KEY, JSON.stringify(C)); } catch (e) { /* ممتلئ */ } }
function setState(state, err = '') { st = { ...st, state, err }; listeners.forEach((f) => { try { f(); } catch (e) { /* */ } }); }
export const on = (fn) => { listeners.add(fn); return () => listeners.delete(fn); };

export function status() {
  return {
    configured: !!(C.url && C.key), url: C.url, signedIn: !!C.session, email: C.session ? C.session.email || '' : '',
    state: st.state, err: st.err, last: st.last, hold: C.hold || {},
  };
}
export const workerInfo = (wid) => C.info[wid] || null;

/* ---------- أدوات ---------- */
const strip = (o, keys) => { const c = { ...o }; for (const k of keys) delete c[k]; return c; };
function stable(v) {
  if (v === null || typeof v !== 'object') return JSON.stringify(v === undefined ? null : v);
  if (Array.isArray(v)) return '[' + v.map(stable).join(',') + ']';
  return '{' + Object.keys(v).filter((k) => v[k] !== undefined).sort().map((k) => JSON.stringify(k) + ':' + stable(v[k])).join(',') + '}';
}
function h(v) {
  const s = stable(v);
  let a = 0xdeadbeef, b = 0x41c6ce57;
  for (let i = 0; i < s.length; i++) { const c = s.charCodeAt(i); a = Math.imul(a ^ c, 2654435761); b = Math.imul(b ^ c, 1597334677); }
  a = Math.imul(a ^ (a >>> 16), 2246822507) ^ Math.imul(b ^ (b >>> 13), 3266489909);
  b = Math.imul(b ^ (b >>> 16), 2246822507) ^ Math.imul(a ^ (a >>> 13), 3266489909);
  return (4294967296 * (2097151 & b) + (a >>> 0)).toString(36);
}
const same = (a, b) => stable(a) === stable(b);
const enc = encodeURIComponent;
const iso = (ms) => new Date(ms).toISOString();
const K = (name) => (C.known[name] = C.known[name] || {});

/* ---------- طلبات REST ---------- */
function cleanUrl(u) { return String(u || '').trim().replace(/\/+$/, '').replace(/\/rest\/v1$/, ''); }

async function raw(path, { method = 'GET', body, headers = {}, auth = true } = {}) {
  const h2 = { apikey: C.key, 'Content-Type': 'application/json', ...headers };
  if (auth && C.session) h2.Authorization = 'Bearer ' + C.session.access;
  let res;
  try {
    res = await fetch(C.url + path, { method, headers: h2, body: body === undefined ? undefined : JSON.stringify(body) });
  } catch (e) { const er = new Error('offline'); er.offline = true; throw er; }
  const txt = await res.text();
  let data = null;
  try { data = txt ? JSON.parse(txt) : null; } catch (e) { data = txt; }
  if (!res.ok) {
    const er = new Error((data && (data.message || data.error_description || data.msg || data.error)) || ('http ' + res.status));
    er.status = res.status; er.code = data && (data.code || data.error_code) || ''; er.data = data;
    throw er;
  }
  return data;
}

let refreshing = null;
async function refresh() {
  if (!C.session || !C.session.refresh) throw Object.assign(new Error('session_lost'), { status: 401 });
  if (!refreshing) {
    refreshing = raw('/auth/v1/token?grant_type=refresh_token', { method: 'POST', body: { refresh_token: C.session.refresh }, auth: false })
      .then((d) => { setSession(d, C.session.email); })
      .finally(() => { refreshing = null; });
  }
  return refreshing;
}
function setSession(d, email) {
  if (!d || !d.access_token) throw new Error('no_session');
  const exp = d.expires_at || Math.floor(Date.now() / 1000) + (d.expires_in || 3600);
  C.session = { access: d.access_token, refresh: d.refresh_token || (C.session && C.session.refresh) || '', exp, email: (d.user && d.user.email) || email || '', uid: (d.user && d.user.id) || (C.session && C.session.uid) || '' };
  saveState();
}
async function api(path, opts) {
  if (C.session && C.session.exp - Math.floor(Date.now() / 1000) < 60) { try { await refresh(); } catch (e) { if (!e.offline) throw e; } }
  try { return await raw(path, opts); } catch (e) {
    if ((e.status === 401 || (e.status === 400 && /jwt/i.test(e.message))) && C.session) { await refresh(); return raw(path, opts); }
    throw e;
  }
}
const rpc = (fn, args) => api('/rest/v1/rpc/' + fn, { method: 'POST', body: args || {} });

/* ---------- الإعداد وتسجيل الدخول ---------- */
export function configure(url, key) {
  const u = cleanUrl(url); const k = String(key || '').trim();
  if (!/^(https:\/\/[^/\s]+|http:\/\/(localhost|127\.0\.0\.1)(:\d+)?)$/.test(u)) throw new Error('الرابط يجب أن يبدأ بـ https:// بلا مسار إضافي');
  if (k.length < 20) throw new Error('المفتاح العام قصير جدًا');
  if (C.url !== u) { C.known = {}; C.cur = {}; C.info = {}; C.backfilled = false; C.session = null; }
  C.url = u; C.key = k; saveState(); setState(C.session ? 'idle' : 'auth');
}

export async function signIn(email, password, create = false) {
  if (!C.url || !C.key) throw new Error('أدخل رابط المشروع والمفتاح أولًا');
  email = String(email || '').trim().toLowerCase();
  if (!email || String(password || '').length < 6) throw new Error('أدخل بريدًا وكلمة سر (6 أحرف على الأقل)');
  let d;
  if (create) {
    d = await raw('/auth/v1/signup', { method: 'POST', body: { email, password }, auth: false }).catch((e) => { throw explain(e); });
    if (!d || !d.access_token) throw new Error('الحساب أُنشئ لكنه يحتاج تأكيد البريد. في Supabase: Authentication ▸ Providers ▸ Email ▸ أوقف «Confirm email» ثم سجّل الدخول.');
  } else {
    d = await raw('/auth/v1/token?grant_type=password', { method: 'POST', body: { email, password }, auth: false }).catch((e) => { throw explain(e); });
  }
  const prevUid = C.session && C.session.uid;
  setSession(d, email);
  if (prevUid && prevUid !== C.session.uid) { C.known = {}; C.cur = {}; C.info = {}; C.backfilled = false; }
  try {
    await rpc('claim_owner');
  } catch (e) {
    C.session = null; saveState();
    if (/owner_exists/.test(e.message)) throw new Error('هذا المشروع له مالك آخر بالفعل. سجّل الدخول بحساب المالك.');
    throw explain(e);
  }
  saveState(); setState('idle'); failures = 0;
  schedule(300);
}

export function signOut() {
  C.session = null; saveState(); setState('auth');
}
export function disconnect() {
  C = blank(); saveState(); setState('off');
}

function explain(e) {
  if (e.offline) return new Error('لا يوجد اتصال بالإنترنت');
  const m = String(e.message || '');
  if (/invalid login/i.test(m)) return new Error('البريد أو كلمة السر غير صحيحة');
  if (/already registered|already been registered/i.test(m)) return new Error('هذا البريد مسجّل. اضغط «دخول» بدل «حساب جديد».');
  if (/anonymous/i.test(m)) return new Error('فعّل الدخول المجهول في Supabase (Anonymous sign-ins)');
  if (e.code === 'PGRST205' || e.code === '42P01' || /schema cache|does not exist/i.test(m)) return new Error('لم يُشغَّل ملف schema.sql في Supabase بعد (SQL Editor).');
  if (e.code === 'PGRST202' || /Could not find the function/i.test(m)) return new Error('ملف schema.sql قديم في Supabase. شغّل النسخة الجديدة كاملة.');
  if (e.status === 401 || /not_signed_in/.test(m)) return new Error('انتهت الجلسة. سجّل الدخول من جديد.');
  if (e.status === 403 || /forbidden|permission denied|row-level/i.test(m)) return new Error('هذا الحساب ليس المالك');
  if (e.status === 429) return new Error('طلبات كثيرة. انتظر قليلًا.');
  return new Error(m || 'خطأ غير معروف');
}

/* ---------- تعريف الجداول ---------- */
const demoWorkers = (S) => new Set(S.workers.filter((w) => w.demo).map((w) => w.id));
const demoShops = (S) => new Set(S.shops.filter((s) => s.demo).map((s) => s.id));
const ENT = {
  workers: { list: (S) => S.workers.filter((w) => !w.demo), row: (w) => ({ id: w.id, data: strip(w, ['id']), deleted: false }) },
  products: { list: (S) => S.products.filter((p) => !p.demo), row: (p) => ({ id: p.id, data: strip(p, ['id']), deleted: false }) },
  shops: {
    list: (S) => S.shops.filter((s) => !s.demo),
    row: (s) => ({ id: s.id, data: strip(s, ['id', 'commune', 'workerId']), commune: s.commune || null, worker_id: s.workerId || null, deleted: false }),
  },
  moves: {
    once: true,
    list: (S) => { const d = demoWorkers(S); return S.moves.filter((m) => !d.has(m.workerId)); },
    row: (m) => ({ id: m.id, ts: m.ts, worker_id: m.workerId || null, type: m.type, pid: m.pid, qty: m.qty, data: { note: m.note || '' }, deleted: false }),
  },
  sales: {
    once: true,
    list: (S) => { const d = demoWorkers(S), ds = demoShops(S); return S.sales.filter((t) => !d.has(t.workerId) && !ds.has(t.shopId)); },
    row: (t) => ({ id: t.id, ts: t.ts, worker_id: t.workerId || null, shop_id: t.shopId, total: t.total, paid: t.paid, data: strip(t, ['id', 'ts', 'workerId', 'shopId', 'total', 'paid']), deleted: false }),
  },
  payments: {
    once: true,
    list: (S) => { const d = demoWorkers(S), ds = demoShops(S); return S.payments.filter((t) => !d.has(t.workerId) && !ds.has(t.shopId)); },
    row: (p) => ({ id: p.id, ts: p.ts, worker_id: p.workerId || null, shop_id: p.shopId, amount: p.amount, data: strip(p, ['id', 'ts', 'workerId', 'shopId', 'amount']), deleted: false }),
  },
};
const PUSH_ORDER = ['workers', 'products', 'shops', 'moves', 'sales', 'payments'];

const sharedSettings = (S) => ({
  currency: S.settings.currency || 'دج',
  business: { name: '', phone: '', address: '', footer: '', ...(S.settings.business || {}) },
  workerPriceEdit: S.settings.workerPriceEdit !== false,
});

/* ---------- الرفع ---------- */
async function upsert(table, rows, conflict = 'id') {
  for (let i = 0; i < rows.length; i += 200) {
    await api(`/rest/v1/${table}?on_conflict=${conflict}`, { method: 'POST', headers: { Prefer: 'resolution=merge-duplicates,return=minimal' }, body: rows.slice(i, i + 200) });
  }
}

/** ما كان معروفًا في السحابة واختفى محليًا */
function goneIds(name, S) {
  const known = K(name); const ids = new Set(ENT[name].list(S).map((x) => ENT[name].row(x).id));
  return Object.keys(known).filter((id) => !ids.has(id) && known[id] !== 'x');
}

async function pushEntity(name, S) {
  const spec = ENT[name]; const known = K(name);
  const rows = []; const hs = [];
  for (const it of spec.list(S)) {
    const r = spec.row(it);
    const hh = spec.once ? '1' : h(r);
    if (known[r.id] !== hh) { rows.push(r); hs.push(hh); }
  }
  // يرفع كل دفعة ويسجّل نجاحها قبل التالية
  for (let i = 0; i < rows.length; i += 200) {
    const part = rows.slice(i, i + 200);
    await upsert(name, part);
    part.forEach((r, j) => { known[r.id] = hs[i + j]; });
  }
}

async function pushDeletes(S) {
  const gone = {}; let total = 0; let live = 0;
  for (const n of PUSH_ORDER) {
    gone[n] = goneIds(n, S); total += gone[n].length;
    live += Object.keys(K(n)).filter((id) => K(n)[id] !== 'x').length;
  }
  // حذف جماعي (مسح/استيراد/خطأ) لا يُرسل تلقائيًا: ينتظر موافقة المالك
  const mass = total >= 4 && (total >= 20 || total >= live * 0.5);
  if (mass && !C.allowMass) { C.hold = { all: total }; return; }
  C.hold = {};
  for (const n of PUSH_ORDER) {
    for (const id of gone[n]) {
      await api(`/rest/v1/${n}?id=eq.${enc(id)}`, { method: 'PATCH', headers: { Prefer: 'return=minimal' }, body: { deleted: true } });
      K(n)[id] = 'x';
    }
  }
}

async function pushTasks(S) {
  const known = K('tasks'); const rows = []; const hs = [];
  const dw = demoWorkers(S);
  const from = addDays(dayKey(), -2);
  for (const day of Object.keys(S.tasks)) {
    if (day < from) continue;
    for (const wid of Object.keys(S.tasks[day])) {
      if (dw.has(wid) || !S.workers.some((w) => w.id === wid)) continue;
      const list = S.tasks[day][wid] || [];
      const key = day + '|' + wid; const hh = h(list);
      if (known[key] !== hh) { rows.push({ day, worker_id: wid, data: list }); hs.push([key, hh]); }
    }
  }
  if (rows.length) { await upsert('tasks', rows, 'day,worker_id'); hs.forEach(([k, v]) => { known[k] = v; }); }
}

async function pushSettings(S) {
  const known = K('settings'); const v = sharedSettings(S); const hh = h(v);
  if (known.shared !== hh) { await upsert('settings', [{ k: 'shared', v }], 'k'); known.shared = hh; }
}

async function push() {
  const S = store.get();
  for (const n of PUSH_ORDER) await pushEntity(n, S);
  await pushDeletes(S);
  await pushTasks(S);
  await pushSettings(S);
  C.allowMass = false;
  saveState();
}

/* ---------- السحب ---------- */
async function fetchRows(table, field = 'updated_at') {
  const cur = C.cur[table] || 0;
  let out = [];
  for (;;) {
    const q = `/rest/v1/${table}?select=*&order=${field}.asc&limit=${PAGE}&offset=${out.length}` + (cur ? `&${field}=gt.${enc(iso(cur - MARGIN_MS))}` : '');
    const rows = await api(q);
    out = out.concat(rows);
    if (rows.length < PAGE) break;
  }
  return out;
}
const maxUpd = (rows, prev) => rows.reduce((m, r) => Math.max(m, Date.parse(r.updated_at) || 0), prev || 0);

function recomputeVans(S) {
  const dw = demoWorkers(S);
  const vans = {};
  for (const w of S.workers) if (!dw.has(w.id)) vans[w.id] = {};
  for (const m of S.moves) {
    if (!vans[m.workerId]) continue;
    if (m.type === 'load') vans[m.workerId][m.pid] = (vans[m.workerId][m.pid] || 0) + m.qty;
    else if (m.type === 'return') vans[m.workerId][m.pid] = (vans[m.workerId][m.pid] || 0) - m.qty;
  }
  for (const t of S.sales) {
    const v = vans[t.workerId]; if (!v) continue;
    for (const l of t.lines) v[l.pid] = (v[l.pid] || 0) - l.qty;
  }
  for (const wid in vans) for (const pid of Object.keys(vans[wid])) { const q = Math.round(vans[wid][pid] * 100) / 100; if (q === 0) delete vans[wid][pid]; else vans[wid][pid] = q; }
  let changed = false;
  for (const wid in vans) { if (!same(S.vans[wid] || {}, vans[wid])) { S.vans[wid] = vans[wid]; changed = true; } }
  return changed;
}

async function pull() {
  const touched = { any: false };
  const results = {};
  for (const t of ['workers', 'products', 'shops', 'moves', 'sales', 'payments', 'tasks']) results[t] = await fetchRows(t);
  const live = await api('/rest/v1/live?select=*');
  const tdays = [dayKey()];
  const hrs = new Date().getHours();
  if (hrs < 3) tdays.push(addDays(dayKey(), -1));
  if (!C.backfilled) { for (let i = 1; i <= 7; i++) tdays.push(addDays(dayKey(), -i)); }
  const trk = {};
  for (const d of new Set(tdays)) {
    const since = {};
    for (const w of store.get().workers) { const pts = store.trackOf(w.id, d); if (pts.length) since[w.id] = pts[pts.length - 1][0]; }
    trk[d] = await rpc('o_tracks', { p_day: d, p_since: since });
  }

  const liveChanged = [];
  store.cloudBatch((S, T) => {
    const dw = demoWorkers(S);

    // العمال: رموز الربط + الاستعادة
    {
      const known = K('workers');
      for (const r of results.workers) {
        C.info[r.id] = { code: r.code || '', claimed_at: r.claimed_at || null, linked: !!r.user_id, deleted: !!r.deleted };
        if (r.deleted) { if (S.workers.some((w) => w.id === r.id) && known[r.id] === 'x') { /* محذوف سحابيًا فقط */ } continue; }
        if (!S.workers.some((w) => w.id === r.id) && known[r.id] === undefined) {
          S.workers.push({ id: r.id, name: 'عامل', phone: '', color: '#8B5CF6', communes: [], products: [], target: 0, active: true, vehicle: '', notes: '', ...r.data });
          S.vans[r.id] = S.vans[r.id] || {}; known[r.id] = h(ENT.workers.row(S.workers[S.workers.length - 1]));
          touched.any = true;
        }
      }
      C.cur.workers = maxUpd(results.workers, C.cur.workers);
    }
    // المنتجات: استعادة فقط
    {
      const known = K('products');
      for (const r of results.products) {
        if (r.deleted || known[r.id] !== undefined || S.products.some((p) => p.id === r.id)) continue;
        S.products.push({ id: r.id, name: 'منتج', unit: 'قطعة', price: 0, cost: 0, stock: 0, min: 0, cat: '', ...r.data });
        known[r.id] = h(ENT.products.row(S.products[S.products.length - 1])); touched.any = true;
      }
      C.cur.products = maxUpd(results.products, C.cur.products);
    }
    // المحلات: العمال قد يضيفون أو يعدّلون
    {
      const known = K('shops');
      for (const r of results.shops) {
        const i = S.shops.findIndex((s) => s.id === r.id);
        if (r.deleted) { if (i >= 0 && known[r.id] !== undefined && known[r.id] !== 'x') { S.shops.splice(i, 1); touched.any = true; } known[r.id] = 'x'; continue; }
        const fromCloud = { id: r.id, ...r.data, commune: r.commune || '', workerId: r.worker_id || '' };
        if (!fromCloud.commune && typeof fromCloud.lat === 'number') { const c = communeAt(fromCloud.lng, fromCloud.lat); if (c) fromCloud.commune = c.id; }
        const cloudHash = h({ id: r.id, data: r.data, commune: r.commune || null, worker_id: r.worker_id || null, deleted: false });
        if (i < 0) {
          if (known[r.id] === 'x') continue;
          S.shops.push(fromCloud); known[r.id] = cloudHash; touched.any = true;
        } else if (known[r.id] === cloudHash) {
          /* صدى رفعنا */
        } else if (known[r.id] !== undefined && known[r.id] === h(ENT.shops.row(S.shops[i]))) {
          S.shops[i] = { ...fromCloud, priceOverrides: fromCloud.priceOverrides || {} }; known[r.id] = cloudHash; touched.any = true;
        }
      }
      C.cur.shops = maxUpd(results.shops, C.cur.shops);
    }
    // المبيعات والتحصيل: من العمال (غير قابلة للتعديل)
    for (const [name, listKey, build] of [
      ['sales', 'sales', (r) => ({ ...r.data, id: r.id, ts: +r.ts, workerId: r.worker_id || '', shopId: r.shop_id || '', total: +r.total, paid: +r.paid })],
      ['payments', 'payments', (r) => ({ ...r.data, id: r.id, ts: +r.ts, workerId: r.worker_id || '', shopId: r.shop_id || '', amount: +r.amount })],
    ]) {
      const known = K(name); const arr = S[listKey];
      for (const r of results[name]) {
        const i = arr.findIndex((x) => x.id === r.id);
        if (r.deleted) { if (i >= 0) { arr.splice(i, 1); touched.any = true; } known[r.id] = 'x'; continue; }
        if (i < 0 && known[r.id] !== 'x') { arr.push(build(r)); touched.any = true; }
        if (known[r.id] !== 'x') known[r.id] = '1';
      }
      C.cur[name] = maxUpd(results[name], C.cur[name]);
    }
    // حركات المخزون: استعادة فقط
    {
      const known = K('moves');
      for (const r of results.moves) {
        if (r.deleted || known[r.id] !== undefined || S.moves.some((m) => m.id === r.id)) continue;
        S.moves.push({ id: r.id, ts: +r.ts, type: r.type, pid: r.pid, qty: +r.qty, workerId: r.worker_id || '', note: (r.data && r.data.note) || '' });
        known[r.id] = '1'; touched.any = true;
      }
      C.cur.moves = maxUpd(results.moves, C.cur.moves);
    }
    // المهام: العامل يغيّر الحالة
    {
      const known = K('tasks');
      for (const r of results.tasks) {
        if (dw.has(r.worker_id)) continue;
        const key = r.day + '|' + r.worker_id; const list = Array.isArray(r.data) ? r.data : [];
        const local = (S.tasks[r.day] && S.tasks[r.day][r.worker_id]) || [];
        const ch = h(list);
        if (known[key] === ch) continue;
        if (known[key] === undefined && !local.length || known[key] === h(local)) {
          (S.tasks[r.day] = S.tasks[r.day] || {})[r.worker_id] = list; known[key] = ch; touched.any = true;
        } else {
          // تعارض: «تمت» تغلب، وما لم يكن محليًا يُضاف
          const merged = local.map((t) => { const c = list.find((x) => x.id === t.id); return c && c.status === 'done' ? { ...t, status: 'done' } : t; });
          for (const c of list) if (!merged.some((t) => t.id === c.id)) merged.push(c);
          (S.tasks[r.day] = S.tasks[r.day] || {})[r.worker_id] = merged; known[key] = ch; touched.any = true;
        }
      }
      C.cur.tasks = maxUpd(results.tasks, C.cur.tasks);
    }
    // المواقع الحية
    for (const r of live || []) {
      if (dw.has(r.worker_id)) continue;
      const d = r.data || {};
      const prev = S.live[r.worker_id];
      if (typeof d.lat === 'number' && typeof d.lng === 'number') {
        if (!prev || (+d.ts || +r.ts) > prev.ts || prev.shift !== d.shift) {
          S.live[r.worker_id] = { ts: +d.ts || +r.ts, lat: d.lat, lng: d.lng, speed: d.speed || 0, heading: d.heading != null ? d.heading : (prev ? prev.heading : null), acc: d.acc || 8, state: d.state || '', shift: d.shift };
          liveChanged.push(r.worker_id);
        }
      } else if (prev && prev.shift !== d.shift) { prev.shift = d.shift; touched.any = true; }
    }
    // المسارات
    for (const day of Object.keys(trk)) {
      const byW = trk[day] || {};
      for (const wid of Object.keys(byW)) {
        if (dw.has(wid)) continue;
        const add = byW[wid]; if (!add || !add.length) continue;
        const cur = ((T[wid] = T[wid] || {})[day] = T[wid][day] || []);
        const last = cur.length ? cur[cur.length - 1][0] : 0;
        for (const p of add) if (p[0] > last) cur.push(p);
        touched.any = true;
      }
    }
    if (recomputeVans(S)) touched.any = true;
  }, 'cloud');
  C.backfilled = true;
  saveState();
  for (const wid of liveChanged) store.emitLive(wid);
  return touched.any;
}

/* ---------- المزامنة ---------- */
const ready = () => !!(C.url && C.key && C.session);

export async function syncNow() {
  if (!ready()) return false;
  if (busy) return false;
  busy = true; setState('syncing');
  try {
    await push();
    await pull();
    failures = 0; st.last = Date.now(); setState('idle');
    return true;
  } catch (e) {
    failures++;
    const er = explain(e);
    if (e.offline) setState('offline', er.message);
    else if (e.status === 401 || /session_lost|not_signed_in|no_session/.test(e.message)) { C.session = null; saveState(); setState('auth', 'انتهت الجلسة. سجّل الدخول من جديد.'); }
    else setState('error', er.message);
    return false;
  } finally { busy = false; }
}

function schedule(ms) {
  clearTimeout(timer);
  if (!started) return;
  const hidden = typeof document !== 'undefined' && document.hidden;
  const base = ms != null ? ms : hidden ? 30000 : 6000;
  const wait = Math.min(60000, base * (failures ? 2 ** Math.min(failures, 4) : 1));
  timer = setTimeout(async () => { if (ready() && !(typeof navigator !== 'undefined' && navigator.onLine === false)) await syncNow(); schedule(); }, wait);
}

/** رفع سريع بعد أي تعديل محلي */
function onLocalChange(scope) {
  if (scope === 'cloud' || !ready()) return;
  clearTimeout(pushTimer);
  pushTimer = setTimeout(() => { syncNow(); }, 1500);
}

export function init() {
  loadState();
  if (started) return;
  started = true;
  if (ready()) setState('idle'); else if (C.url && C.key) setState('auth'); else setState('off');
  store.on('change', onLocalChange);
  if (typeof document !== 'undefined') document.addEventListener('visibilitychange', () => { if (!document.hidden && ready()) schedule(200); });
  if (typeof window !== 'undefined') window.addEventListener('online', () => { failures = 0; if (ready()) schedule(300); });
  if (ready()) schedule(800);
}

/* ---------- أفعال المالك ---------- */
export async function rotateCode(wid) {
  if (!ready()) throw new Error('اربط السحابة أولًا');
  await syncNow(); // يضمن وجود العامل في القاعدة
  const code = await rpc('rotate_worker_code', { p_id: wid }).catch((e) => { throw explain(e); });
  C.info[wid] = { ...(C.info[wid] || {}), code, claimed_at: null, linked: false };
  saveState(); setState(st.state, st.err);
  return code;
}
/** يوافق على رفع حذف جماعي محلي إلى السحابة */
export async function approveDeletes() { C.allowMass = true; C.hold = {}; saveState(); return syncNow(); }
/** يتجاهل الحذف المحلي ويسترجع من السحابة */
export async function restoreHeld() {
  const S = store.get();
  for (const n of PUSH_ORDER) {
    const known = K(n); const ids = new Set(ENT[n].list(S).map((x) => ENT[n].row(x).id));
    for (const id of Object.keys(known)) if (!ids.has(id)) delete known[id];
    C.cur[n] = 0;
  }
  C.hold = {}; saveState(); return syncNow();
}
export const _debug = { get C() { return C; }, h, stable };
