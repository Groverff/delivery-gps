/* مركز القيادة — نسخة المالك: تجميع الواجهة (تصميم C) والخريطة والملاحة */
import * as store from './store.js';
import * as MV from './map.js';
import * as nav from './nav.js';
import * as ui from './ui.js';
import * as sim from './sim.js';
import * as cloud from './cloud.js';
import { seedDemo } from './seed.js';
import { ic } from './icons.js';
import { state as geo, loadBoundaries, clearBoundariesCache, communeAt } from './geo.js';
import { esc, hhmm, hhmmss, ago, dayKey, moneyShort, fmtDist, hav, num } from './util.js';
import { communeColor, colorsMap, workerStatus, shopColor, todayContext, communeName } from './common.js';
import { openWorkers, openWorker } from '../views/workers.js';
import { openZones, zoneSheet } from '../views/zones.js';
import { openShops, openShop } from '../views/shops.js';
import { openProducts } from '../views/products.js';
import { openInventory } from '../views/inventory.js';
import { openSales, saleSheet, saleForm } from '../views/sales.js';
import { openCollections } from '../views/sales.js';
import { openReports } from '../views/reports.js';
import { openPlan } from '../views/plan.js';
import { openAlerts, openLastUpdate, openSettings } from '../views/misc.js';
import * as replay from '../views/replay.js';

const $ = (s, r = document) => r.querySelector(s);
let sel = ''; // بلدية محددة في الشرائح
let appEl;
const { m } = ui;

/* ======================== الهيكل ======================== */
function shell() {
  appEl = $('#app');
  appEl.innerHTML = `
  <div id="map" class="mapbox"></div><div class="horizon"></div>
  <div id="hud" class="hud" hidden></div>
  <div id="replay" class="replay" hidden></div>
  <header class="topbar">
    <button class="avatar-btn" data-a="settings" aria-label="الإعدادات"><span id="ownerInit">م</span></button>
    <button class="capsule" data-a="lastupdate" aria-label="آخر تحديث"><i class="live-dot"></i><span><small>آخر تحديث</small><b id="lastTime">--:--:--</b></span></button>
    <button class="ib glass" data-a="refresh" aria-label="تحديث">${ic('refresh')}</button>
    <button class="ib glass bell" data-a="alerts" aria-label="التنبيهات">${ic('bell')}<i id="bellN" hidden>0</i></button>
  </header>
  <div class="chips" id="chips"></div>
  <section class="summary" id="summary"></section>
  <div class="mapbtns">
    <button class="ib glass" data-a="layers" aria-label="نمط الخريطة">${ic('layers')}</button>
    <button class="ib glass" data-a="tilt" aria-label="ثلاثي الأبعاد">${ic('compass')}</button>
    <button class="ib glass" data-a="locate" aria-label="موقعي">${ic('locate')}</button>
    <button class="ib glass" data-a="fit" aria-label="كل الولاية">${ic('zones')}</button>
  </div>
  <button class="recenter" id="recenter" hidden data-a="recenter">${ic('nav')}إعادة التمركز</button>
  <nav class="dock" id="dock" aria-label="التنقل">
    <button data-a="home" class="on">${ic('map')}<span>الخريطة</span></button>
    <button data-a="workers">${ic('users')}<span>العمال</span></button>
    <button class="launch" data-a="launcher" aria-label="القائمة الرئيسية">${ic('grid')}</button>
    <button data-a="sales">${ic('receipt')}<span>المبيعات</span></button>
    <button data-a="reports">${ic('chart')}<span>التقارير</span></button>
  </nav>
  <div id="launcher" class="launcher" hidden></div>
  <div id="picker" class="picker" hidden><div class="cross">${ic('pin')}</div><div class="pk-bar"><p>حرّك الخريطة ليكون الدبوس على موقع العميل</p><div><button class="btn ghost" data-pk="cancel">إلغاء</button><button class="btn ghost" data-pk="me">${ic('locate')}موقعي</button><button class="btn primary" data-pk="ok">تأكيد الموقع</button></div></div></div>
  <div id="pages"></div><div id="sheets"></div><div id="toasts"></div>`;
  ui.mount({ pages: $('#pages'), sheets: $('#sheets'), toasts: $('#toasts') });
  nav.mount($('#hud'));
  replay.mount($('#replay'));
}

/* ======================== الصفحة الرئيسية ======================== */
function renderChips() {
  const box = $('#chips');
  if (!geo.list.length) {
    box.innerHTML = `<button class="chip warn" data-a="reloadBounds">${geo.status === 'loading' ? 'جارٍ تحميل حدود البلديات…' : 'حدود البلديات غير محمّلة — اضغط للمحاولة'}</button>`;
    return;
  }
  const S = store.get();
  const keep = box.scrollLeft;
  box.innerHTML = `<button class="chip ${sel ? '' : 'on'}" data-chip="">كل الولاية</button>` + geo.list.map((c) => `<button class="chip ${sel === c.id ? 'on' : ''} ${S.settings.hidden[c.id] ? 'dim' : ''}" data-chip="${c.id}" style="--c:${communeColor(c.id)}"><i class="dt"></i>${esc(c.ar)}</button>`).join('');
  box.scrollLeft = keep;
}

function renderSummary() {
  const S = store.get(); const day = dayKey();
  const sales = store.salesFor({ from: day, to: day, communeId: sel });
  const t = store.totals(sales);
  const ws = sel ? S.workers.filter((w) => w.communes.includes(sel)) : S.workers;
  const act = ws.filter((w) => ['live', 'moving'].includes(workerStatus(w).kind)).length;
  const shops = S.shops.filter((s) => !sel || s.commune === sel);
  const target = ws.reduce((a, w) => a + (+w.target || 0), 0);
  const pct = target ? Math.min(100, (t.total / target) * 100) : shops.length ? Math.min(100, (t.shops / shops.length) * 100) : 0;
  $('#summary').innerHTML = `
    <div class="sm-head"><b>${sel ? esc(communeName(sel)) : 'ولاية البليدة'}</b><small>${S.settings.demo ? 'بيانات تجريبية · ' : ''}اليوم</small></div>
    <div class="sm-grid"><div class="sm-s main"><small>المبيعات</small><b>${m(t.total)}</b></div><div class="sm-s"><small>العمال النشطون</small><b>${act}<em>/${ws.length}</em></b></div><div class="sm-s"><small>العملاء</small><b>${t.shops}<em>/${shops.length}</em></b></div></div>
    <div class="prog"><i style="width:${pct}%"></i></div>`;
}

function updateTop() {
  const S = store.get();
  const last = Math.max(0, ...Object.values(S.live).map((l) => l.ts));
  $('#lastTime').textContent = last ? hhmmss(last) : '--:--:--';
  const fresh = S.workers.some((w) => ['live', 'moving'].includes(workerStatus(w).kind));
  $('.capsule').classList.toggle('stale', !fresh);
  const n = store.computeAlerts().filter((a) => a.sev !== 'info').length;
  const b = $('#bellN'); b.hidden = !n; b.textContent = n > 9 ? '9+' : n;
  $('#ownerInit').textContent = [...String(S.settings.owner || 'م').replace(/^ال/, '')][0] || 'م';
}

function workerEntries() {
  const S = store.get(); const now = Date.now();
  return S.workers.map((w, i) => {
    const l = store.liveOf(w.id); const st = workerStatus(w, now);
    if (!l || !w.active) return { id: w.id, lat: null };
    const tag = st.kind === 'stale' ? w.name + ' · ' + st.age : st.kind === 'moving' ? w.name + ' · ' + st.kmh + ' كم/س' : w.name;
    return { id: w.id, n: (w.name.match(/\d+/) || [i + 1])[0], name: w.name, color: w.color, lat: l.lat, lng: l.lng, heading: l.heading, speed: l.speed, moving: st.kind === 'moving', stale: st.kind === 'stale' || st.kind === 'off', tag };
  });
}
function refreshWorkers() {
  if (!MV.getMap() || replay.isActive()) return;
  const list = workerEntries();
  const me = nav.meEntry(); if (me) list.push(me);
  MV.setWorkers(list);
}
function refreshShops() {
  if (!MV.getMap()) return;
  const S = store.get(); const ctx = todayContext();
  MV.setShops(S.shops.filter((s) => !sel || s.commune === sel).map((s) => ({ id: s.id, name: s.name, lat: s.lat, lng: s.lng, c: shopColor(s, ctx) })));
}
function refreshCommunes() {
  if (!MV.getMap()) return;
  const S = store.get(); const st = S.settings;
  const day = dayKey(); const heights = {};
  if (st.extrude) { let mx = 1; const v = {}; for (const c of geo.list) { v[c.id] = store.communeDay(c.id, day, day).total; mx = Math.max(mx, v[c.id]); } for (const c of geo.list) heights[c.id] = (v[c.id] / mx) * 4200; }
  MV.setCommunes({ colors: colorsMap(), hidden: st.hidden, heights, extrude: st.extrude, labels: st.showLabels });
}
const refreshAll = () => { renderChips(); renderSummary(); updateTop(); refreshWorkers(); refreshShops(); };
let applied = '';
function applyMapSettings() {
  if (!MV.getMap()) return;
  const st = store.settings();
  MV.setStyleKind(st.mapStyle); MV.setLang(st.mapLang); MV.setBuildings(st.buildings3d); MV.setTerrain(st.terrain); MV.setFx(st.fx);
  const sig = [st.mapStyle, st.mapLang].join();
  applied = sig;
}

/* ======================== أوراق صغيرة على الخريطة ======================== */
function workerCard(id) {
  const w = store.worker(id); if (!w) return;
  const st = workerStatus(w); const day = dayKey(); const d = store.workerDay(id, day); const l = store.liveOf(id);
  const next = store.tasksOf(day, id).find((t) => t.status === 'todo'); const ns = next && store.shop(next.shopId);
  const c = l ? communeAt(l.lng, l.lat) : null;
  ui.sheet({
    title: w.name, cls: 'compact',
    body: `<div class="wk-head">${ui.avatar(w, 'lg')}<div><p><i class="st st-${st.kind}"></i>${st.label}${st.kmh ? ' · ' + st.kmh + ' كم/س' : ''}</p><small>${l ? 'آخر تحديث ' + hhmm(l.ts) + ' (' + st.age + ')' : 'لا توجد بيانات'}${c ? ' · ' + esc(c.ar) : ''}</small></div></div>
    <div class="kpis k3">${ui.kpi('مبيعات اليوم', m(d.total))}${ui.kpi('عملاء', d.shops)}${ui.kpi('مسافة', d.km.toFixed(1) + ' كم')}</div>
    ${ns ? `<div class="kv"><span>وجهته التالية</span><b>${esc(ns.name)}${l ? ' · ' + fmtDist(hav(l, ns)) : ''}</b></div>` : '<div class="kv"><span>وجهته التالية</span><b>لا محطات</b></div>'}`,
    actions: `<button class="btn primary" data-n>${ic('nav')}تتبع مباشر</button><button class="btn ghost" data-r>${ic('history')}المسار</button><button class="btn ghost" data-p>الملف</button>`,
    onMount(el, ctl) {
      el.querySelector('[data-n]').addEventListener('click', () => { ctl.close(); setTimeout(() => ui.go('chase', id), 120); });
      el.querySelector('[data-r]').addEventListener('click', () => { ctl.close(); setTimeout(() => ui.go('replay', { wid: id, day }), 120); });
      el.querySelector('[data-p]').addEventListener('click', () => { ctl.close(); setTimeout(() => openWorker(id), 120); });
    },
  });
}
function shopCard(id) {
  const s = store.shop(id); if (!s) return;
  const bal = store.shopBalance(id);
  ui.sheet({
    title: s.name, cls: 'compact',
    body: `<p class="mut"><i class="dt" style="background:${communeColor(s.commune)}"></i>${esc(communeName(s.commune))}${s.address ? ' · ' + esc(s.address) : ''}</p><div class="kpis"><div class="kpi ${bal > 0 ? 'warn' : ''}"><small>المستحق</small><b>${m(bal)}</b></div>${s.phone ? `<a class="btn ghost" href="tel:${esc(s.phone)}">${ic('phone')}${esc(s.phone)}</a>` : ''}</div>`,
    actions: `<button class="btn primary" data-n>${ic('nav')}ملاحة إليه</button><button class="btn ghost" data-o>الملف</button>`,
    onMount(el, ctl) {
      el.querySelector('[data-n]').addEventListener('click', () => { ctl.close(); setTimeout(() => ui.go('navMe', id), 120); });
      el.querySelector('[data-o]').addEventListener('click', () => { ctl.close(); setTimeout(() => openShop(id), 120); });
    },
  });
}

/* ======================== القائمة الرئيسية (launcher) ======================== */
function openLauncher() {
  const S = store.get(); const day = dayKey();
  const act = S.workers.filter((w) => ['live', 'moving'].includes(workerStatus(w).kind)).length;
  const t = store.totals(store.salesFor({ from: day, to: day }));
  const al = store.computeAlerts().filter((a) => a.sev !== 'info').length;
  const bal = store.balances(); const debt = Object.values(bal).reduce((a, v) => a + Math.max(0, v), 0);
  const L = $('#launcher');
  const tile = (a, icon, title, sub, cls = '') => `<button class="tile ${cls}" data-go="${a}"><span class="ti">${ic(icon)}</span><b>${title}</b><small>${sub}</small></button>`;
  L.innerHTML = `<div class="ln-bd" data-ln="x"></div><div class="ln-sheet"><div class="ln-h"><div><h2>مركز القيادة</h2><p>${esc(S.settings.owner)} · ${S.settings.demo ? 'وضع تجريبي' : 'نسخة المالك'}</p></div><button class="ib" data-ln="x" aria-label="إغلاق">${ic('close')}</button></div>
    <button class="tile hero" data-go="home"><span class="ti">${ic('live')}</span><div><b>الخريطة المباشرة</b><small>${act} عمال نشطون الآن · ${S.shops.length} عميل</small></div><i class="pulse"></i></button>
    <div class="tiles">
      ${tile('workers', 'users', 'العمال', S.workers.length + ' عامل · ' + act + ' نشط')}
      ${tile('zones', 'zones', 'المناطق', geo.list.length + ' بلدية')}
      ${tile('sales', 'receipt', 'المبيعات', m(t.total))}
      ${tile('inventory', 'box', 'المخزون', S.products.length + ' منتج')}
      ${tile('replay', 'route', 'المسارات 4D', 'أعد تشغيل رحلة عامل')}
      ${tile('reports', 'chart', 'التقارير', 'الأداء والأرباح')}
    </div>
    <div class="tiles4">
      ${tile('products', 'tag', 'الأسعار', '', 'sm')}${tile('plan', 'tasks', 'الخطة', '', 'sm')}${tile('shops', 'store', 'العملاء', '', 'sm')}${tile('collections', 'wallet', 'التحصيل', debt ? moneyShort(debt) : '', 'sm')}
    </div>
    <div class="tiles tail">${tile('alerts', 'bell', 'التنبيهات', al ? al + ' تحتاج انتباه' : 'لا شيء عاجل')}${tile('settings', 'sliders', 'الإعدادات', 'الخريطة والنسخ')}</div></div>`;
  L.hidden = false; requestAnimationFrame(() => L.classList.add('in'));
}
function closeLauncher() { const L = $('#launcher'); L.classList.remove('in'); setTimeout(() => (L.hidden = true), 220); }

/* ======================== تسجيل الوجهات ======================== */
function leaveMap() { ui.closeSheets(); if (ui.pageCount()) ui.closeAll(); }
function register() {
  const R = ui.register;
  R('workers', openWorkers); R('worker', openWorker); R('zones', openZones); R('shops', openShops); R('shop', openShop); R('products', openProducts);
  R('inventory', openInventory); R('sales', openSales); R('sale', saleSheet); R('collections', openCollections); R('reports', openReports);
  R('plan', openPlan); R('alerts', openAlerts); R('settings', openSettings); R('lastupdate', openLastUpdate); R('zone', zoneSheet);
  R('home', () => { closeLauncher(); leaveMap(); });
  R('replay', (a) => {
    closeLauncher();
    if (a && a.wid) { leaveMap(); setTimeout(() => replay.start(a), 160); return; }
    const S = store.get();
    ui.sheet({ title: 'اختر العامل', body: S.workers.map((w) => `<button class="row" data-w="${w.id}">${ui.avatar(w)}<div class="r-b"><b>${esc(w.name)}</b></div>${ic('left')}</button>`).join('') || '<p class="mut">لا عمال</p>', onMount(el, c) { el.addEventListener('click', (e) => { const b = e.target.closest('[data-w]'); if (b) { c.close(); setTimeout(() => ui.go('replay', { wid: b.dataset.w, day: dayKey() }), 150); } }); } });
  });
  R('chase', (wid) => { closeLauncher(); leaveMap(); if (replay.isActive()) replay.stop(); setTimeout(() => nav.start({ src: 'worker', wid }), 160); });
  R('navMe', (shopId) => { const s = store.shop(shopId); if (!s) return; closeLauncher(); leaveMap(); setTimeout(() => nav.start({ src: 'me', dest: { lat: s.lat, lng: s.lng, name: s.name, shopId } }), 160); });
  R('focus', (wid) => { const l = store.liveOf(wid); leaveMap(); if (l) setTimeout(() => MV.flyTo(l.lat, l.lng, 16.2, 50), 200); else ui.toast('لا موقع لهذا العامل', 'warn'); });
  R('focusAll', () => { leaveMap(); const pts = store.get().workers.map((w) => store.liveOf(w.id)).filter(Boolean); setTimeout(() => MV.fitPoints(pts, 90), 200); });
  R('focusCommune', (id) => { leaveMap(); selectCommune(id); });
  R('focusShop', (id) => { const s = store.shop(id); leaveMap(); if (s) setTimeout(() => MV.flyTo(s.lat, s.lng, 17, 55), 200); });
  R('focusPoint', (p) => { leaveMap(); setTimeout(() => MV.flyTo(p.lat, p.lng, 17.5, 55), 200); });
  R('reloadBounds', async () => { clearBoundariesCache(); geo.status = 'loading'; renderChips(); await loadBoundaries({ force: true }); onBoundaries(true); });
  R('pickLocation', pickLocation);
}

function selectCommune(id) {
  sel = id || '';
  MV.highlightCommune(sel || null);
  refreshAll();
  if (sel) { const c = geo.byId.get(sel); if (c) MV.fit([[c.bbox[0], c.bbox[1]], [c.bbox[2], c.bbox[3]]], { top: 150, bottom: 260, left: 30, right: 30 }); } else MV.fitWilaya();
}

function pickLocation(init) {
  return new Promise((res) => {
    const P = $('#picker'); document.body.classList.add('picking'); P.hidden = false;
    if (init) MV.flyTo(init.lat, init.lng, 17, 0); else if (store.get().settings.depot) { const d = store.get().settings.depot; MV.flyTo(d.lat, d.lng, 15, 0); }
    const done = (v) => { P.hidden = true; document.body.classList.remove('picking'); P.removeEventListener('click', h); res(v); };
    const h = (e) => {
      const b = e.target.closest('[data-pk]'); if (!b) return;
      if (b.dataset.pk === 'ok') done(MV.center());
      else if (b.dataset.pk === 'cancel') done(null);
      else if (navigator.geolocation) navigator.geolocation.getCurrentPosition((p) => MV.flyTo(p.coords.latitude, p.coords.longitude, 18, 0), () => ui.toast('تعذّر تحديد موقعك', 'warn'), { enableHighAccuracy: true, timeout: 12000 });
    };
    P.addEventListener('click', h);
  });
}

/* ======================== أحداث الواجهة ======================== */
function wire() {
  appEl.addEventListener('click', (e) => {
    const ln = e.target.closest('[data-ln]'); if (ln) return closeLauncher();
    const g = e.target.closest('[data-go]'); if (g) { closeLauncher(); const k = g.dataset.go; setTimeout(() => ui.go(k), 120); return; }
    const chip = e.target.closest('[data-chip]'); if (chip) return selectCommune(chip.dataset.chip);
    const a = e.target.closest('[data-a]'); if (!a) return;
    const k = a.dataset.a;
    if (k === 'launcher') return $('#launcher').hidden ? openLauncher() : closeLauncher();
    if (k === 'refresh') { refreshAll(); a.classList.add('spin'); setTimeout(() => a.classList.remove('spin'), 700); return; }
    if (k === 'layers') return styleSheet();
    if (k === 'tilt') { const m3 = MV.getMap(); m3.easeTo({ pitch: m3.getPitch() > 20 ? 0 : 58, duration: 600 }); return; }
    if (k === 'fit') return selectCommune('');
    if (k === 'locate') return locateMe();
    if (k === 'recenter') return;
    if (k === 'reloadBounds') return ui.go('reloadBounds');
    if (k === 'home') { closeLauncher(); return leaveMap(); }
    ui.go(k);
  });
  MV.on('worker', workerCard); MV.on('shop', shopCard); MV.on('commune', (id) => zoneSheet(id)); MV.on('sale', (id) => saleSheet(id));
  MV.on('userMove', () => { if (MV.following()) { MV.follow(null); $('#recenter').hidden = !nav.isActive(); } });
  MV.on('styleError', () => { ui.toast('تعذّر تحميل الخريطة الليلية — تحويل إلى الخريطة العادية', 'warn'); store.updateSettings({ mapStyle: 'osm' }); });
  nav.onEvent('toast', (t) => ui.toast(t, 'warn'));
  nav.onEvent('me', () => refreshWorkers());
  nav.onEvent('stop', () => { refreshWorkers(); $('#recenter').hidden = true; MV.fitWilaya(); });
  nav.onEvent('detached', () => ($('#recenter').hidden = false));
  nav.onEvent('recenter', () => ($('#recenter').hidden = true));
  replay.onEvent('stop', () => { refreshWorkers(); MV.fitWilaya(); });
  $('#recenter').addEventListener('click', () => { const s = nav.session(); if (s) { MV.follow(s.src === 'me' ? '__me' : s.wid, { pitch: 62, zoom: 17.2 }); $('#recenter').hidden = true; } });
  store.on('error', (msg) => ui.toast(msg, 'warn'));
  const rf = (() => { let t; const sc = new Set(); return (scope) => { sc.add(scope); clearTimeout(t); t = setTimeout(() => { const has = (...k) => k.some((x) => sc.has(x)); if (has('settings', 'all')) applyMapSettings(); if (has('all', 'shops', 'tasks', 'sales', 'workers', 'payments')) refreshShops(); if (has('workers', 'all')) refreshWorkers(); if (has('settings', 'all', 'sales', 'workers')) refreshCommunes(); sc.clear(); renderChips(); renderSummary(); updateTop(); }, 120); }; })();
  store.on('change', rf);
  store.on('live', ({ workerId, fix }) => { MV.moveWorker(workerId, fix); });
  setInterval(() => { if (!replay.isActive()) { refreshWorkers(); } renderSummary(); updateTop(); }, 3000);
  // أزرار الرادار/الصفحات لا تحتاج شيئًا إضافيًا؛ زر الرجوع يعالج في ui.js
}

function styleSheet() {
  const st = store.settings();
  ui.sheet({ title: 'نمط الخريطة', cls: 'compact',
    body: ui.seg('mapStyle', [['night', 'ليلية'], ['osm', 'عادية'], ['sat', 'قمر صناعي']], st.mapStyle) + `<label class="chk wide ${st.buildings3d ? 'on' : ''}"><input type="checkbox" data-b3d ${st.buildings3d ? 'checked' : ''}>مباني ثلاثية الأبعاد</label><label class="chk wide ${st.terrain ? 'on' : ''}"><input type="checkbox" data-ter ${st.terrain ? 'checked' : ''}>تضاريس</label>`,
    onMount(el) { ui.bindSeg(el, (n, v) => store.updateSettings({ [n]: v })); el.addEventListener('change', (e) => { if (e.target.hasAttribute('data-b3d')) store.updateSettings({ buildings3d: e.target.checked }); if (e.target.hasAttribute('data-ter')) store.updateSettings({ terrain: e.target.checked }); e.target.closest('.chk').classList.toggle('on', e.target.checked); }); } });
}
function locateMe() {
  if (!navigator.geolocation) return ui.toast('الموقع غير مدعوم', 'warn');
  navigator.geolocation.getCurrentPosition((p) => { MV.setMe({ lat: p.coords.latitude, lng: p.coords.longitude }); MV.flyTo(p.coords.latitude, p.coords.longitude, 16.5, 45); }, () => ui.toast('تعذّر تحديد موقعك — فعّل إذن الموقع', 'warn'), { enableHighAccuracy: true, timeout: 15000 });
}

/* ======================== الإقلاع ======================== */
function onBoundaries(manual) {
  if (geo.status === 'ready') {
    store.recomputeCommunes();
    const S = store.get();
    if (!S.workers.length && !S.settings.demoDismissed && !S.settings.demo) { seedDemo(); sim.resetSim(); firstRun(); }
    refreshCommunes(); refreshAll();
    if (manual) ui.toast('تم تحميل ' + geo.list.length + ' بلدية', 'ok');
    const mm = MV.getMap(); if (mm && !mm.__fitted) { mm.__fitted = true; MV.fitWilaya(); }
  } else { renderChips(); ui.toast('تعذّر تحميل حدود البلديات: ' + (geo.error || ''), 'warn'); }
}
function firstRun() {
  let seen = false; try { seen = localStorage.getItem('dist.welcome') === '1'; } catch (e) { /* */ }
  if (seen) return;
  try { localStorage.setItem('dist.welcome', '1'); } catch (e) { /* */ }
  ui.sheet({ title: 'مرحبًا بك في مركز القيادة', body: `<p>هذه <b>نسخة المالك</b> وتعمل الآن بوضع تجريبي: 4 عمال افتراضيين يتحركون ويبيعون في بلديات الولاية لتتعرّف على النظام.</p><ul class="tips"><li>اضغط على أي عامل في الخريطة لتتبّعه بكاميرا المطاردة.</li><li>الزر البنفسجي في الأسفل يفتح كل الأقسام.</li><li>عدّل الأسعار والمنتجات والعملاء لتصبح بياناتك الحقيقية، ثم احذف التجريبي من الإعدادات.</li></ul><p class="mut">الأسماء والأسعار والمواقع التجريبية اصطناعية. العمال الحقيقيون يتطلبون نسخة العامل وخادمًا — الخطوة التالية.</p>`, actions: '<button class="btn primary" data-close>ابدأ</button>' });
}

async function boot() {
  store.load();
  shell(); register(); wire();
  const st = store.settings();
  if (!window.maplibregl) { $('#map').innerHTML = '<div class="nomap"><p>تعذّر تحميل مكتبة الخريطة. افتح التطبيق مرة واحدة مع الإنترنت.</p></div>'; }
  else {
    MV.init($('#map'), window.maplibregl, { style: st.mapStyle, lang: st.mapLang });
    await MV.ready;
    applyMapSettings();
  }
  renderChips(); renderSummary(); updateTop();
  loadBoundaries().then(() => onBoundaries(false));
  refreshShops(); refreshWorkers();
  sim.startSim();
  cloud.init();
  const sp = $('#splash'); if (sp) { sp.classList.add('out'); setTimeout(() => sp.remove(), 400); }
  if ('serviceWorker' in navigator) navigator.serviceWorker.register('./sw.js', { scope: './' }).catch(() => {});
  window.__dist = { store, MV, nav, ui, sim, geo, replay, cloud };
  window.addEventListener('pagehide', store.flush);
}
boot().catch((e) => { console.error(e); const s = document.getElementById('splash'); if (s) s.innerHTML = '<p style="padding:24px">حدث خطأ أثناء التشغيل: ' + esc(e.message || e) + '</p>'; });
