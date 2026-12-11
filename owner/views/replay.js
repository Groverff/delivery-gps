/* إعادة المسار رباعية الأبعاد: المكان (3D) + الزمن. تشغيل/تسريع/تمرير مع المبيعات والتوقفات */
import * as store from '../js/store.js';
import * as MV from '../js/map.js';
import * as ui from '../js/ui.js';
import { ic } from '../js/icons.js';
import { esc, hav, bearing, hhmmss, hhmm, dayKey, addDays, dayLabel, fmtDur, clamp, moneyShort } from '../js/util.js';
import { communeName } from '../js/common.js';

let root = null, el = {};
let R = null; // الجلسة
let raf = 0;
const cb = {};
export const onEvent = (k, f) => (cb[k] = f);
export const isActive = () => !!R;

export function mount(container) {
  root = container;
  root.innerHTML = `
  <div class="rp-top"><button class="ib" data-x aria-label="إغلاق">${ic('close')}</button><div class="rp-t"><b class="rp-who"></b><small class="rp-day"></small></div><div class="rp-dn"><button class="ib sm" data-d="-1">${ic('right')}</button><button class="ib sm" data-d="1">${ic('left')}</button></div></div>
  <div class="rp-ev" hidden></div>
  <div class="rp-clock"><b>--:--:--</b><small></small></div>
  <div class="rp-panel">
    <input type="range" class="rp-sl" min="0" max="1000" value="0" aria-label="الزمن">
    <div class="rp-ct"><button class="ib big" data-play aria-label="تشغيل">${ic('play')}</button><div class="rp-sp">${ui.seg('sp', [['1', '1×'], ['10', '10×'], ['60', '60×'], ['300', '300×']], '60')}</div><button class="ib" data-cam aria-label="الكاميرا">${ic('cube')}</button><button class="ib" data-stop aria-label="التوقف التالي">${ic('flag')}</button></div>
    <div class="rp-st"><div><small>المسافة</small><b data-k="km">0</b></div><div><small>السرعة</small><b data-k="sp">0</b></div><div><small>التوقفات</small><b data-k="stops">0</b></div><div><small>المبيعات</small><b data-k="sales">0</b></div></div>
  </div>`;
  el = { who: root.querySelector('.rp-who'), day: root.querySelector('.rp-day'), clock: root.querySelector('.rp-clock b'), clockSub: root.querySelector('.rp-clock small'), sl: root.querySelector('.rp-sl'), play: root.querySelector('[data-play]'), ev: root.querySelector('.rp-ev') };
  root.addEventListener('click', (e) => {
    if (!R) return;
    if (e.target.closest('[data-x]')) return stop();
    if (e.target.closest('[data-play]')) return toggle();
    const d = e.target.closest('[data-d]'); if (d) { const nd = addDays(R.day, +d.dataset.d); if (nd <= dayKey()) load(R.wid, nd); return; }
    if (e.target.closest('[data-cam]')) { R.chase = !R.chase; applyCam(); return; }
    if (e.target.closest('[data-stop]')) { const s = R.stops.find((x) => x.from > R.t * 1000 + 500); if (s) seek(s.from / 1000 - 20); else ui.toast('لا توقف تالٍ'); return; }
    const sp = e.target.closest('[data-seg=sp] button'); if (sp) { R.speed = +sp.dataset.v; root.querySelectorAll('[data-seg=sp] button').forEach((b) => b.classList.toggle('on', b === sp)); }
  });
  el.sl.addEventListener('input', () => { if (R) seek(R.t0 + (el.sl.value / 1000) * (R.t1 - R.t0)); });
}

export function start({ wid, day }) {
  document.body.classList.add('replay-on');
  root.hidden = false;
  R = { wid, day: day || dayKey(), speed: 60, playing: false, chase: false, t: 0, pts: [], stops: [], sales: [], i: 0, cumKm: [], lastDraw: 0, lastEv: -1 };
  load(wid, R.day);
}

function load(wid, day) {
  const w = store.worker(wid);
  MV.clearOverlays();
  pause();
  const pts = store.trackOf(wid, day).slice().sort((a, b) => a[0] - b[0]);
  R.wid = wid; R.day = day; R.pts = pts;
  el.who.textContent = w ? w.name : 'عامل';
  el.day.textContent = dayLabel(day) + (pts.length ? ' · ' + pts.length + ' نقطة' : '');
  if (pts.length < 2) {
    el.clock.textContent = '--:--:--'; el.clockSub.textContent = 'لا مسار مسجّل لهذا اليوم';
    MV.setWorkers([]); setStats(0, 0, 0, 0); el.sl.value = 0; R.t0 = R.t1 = 0;
    return;
  }
  R.t0 = pts[0][0]; R.t1 = pts[pts.length - 1][0]; R.t = R.t0;
  R.cumKm = [0]; for (let i = 1; i < pts.length; i++) { const d = hav({ lat: pts[i - 1][1], lng: pts[i - 1][2] }, { lat: pts[i][1], lng: pts[i][2] }); R.cumKm.push(R.cumKm[i - 1] + (d < 3000 ? d / 1000 : 0)); }
  R.stops = store.detectStops(pts, { minSec: 150, radius: 45 });
  R.sales = store.salesFor({ from: day, to: day, workerId: wid }).slice().sort((a, b) => a.ts - b.ts);
  MV.setTrail(pts, { dim: true });
  MV.setStops(R.stops);
  MV.setSalePins(R.sales.filter((s) => s.lat != null).map((s) => ({ id: s.id, lat: s.lat, lng: s.lng, label: moneyShort(s.total) })));
  MV.setTrailDone([]);
  const ps = pts.map((p) => ({ lat: p[1], lng: p[2] }));
  MV.setWorkers([entry(pts[0], 0, w)]);
  MV.fitPoints(ps, 90);
  R.i = 0; R.lastEv = -1;
  render(true);
}

function entry(p, heading, w) { return { id: '__replay', n: w ? (w.name.match(/\d+/) || [w.name[0]])[0] : '؟', name: w ? w.name : '', color: w ? w.color : '#C084FC', lat: p[1], lng: p[2], heading, speed: 0, moving: true, tag: '' }; }

function idxAt(t) {
  const p = R.pts; let lo = 0, hi = p.length - 1;
  while (lo < hi) { const mid = (lo + hi + 1) >> 1; if (p[mid][0] <= t) lo = mid; else hi = mid - 1; }
  return lo;
}
function stateAt(t) {
  const p = R.pts, i = idxAt(t), a = p[i], b = p[Math.min(i + 1, p.length - 1)];
  let f = 0; const gap = b[0] - a[0];
  if (gap > 0 && gap < 180) f = clamp((t - a[0]) / gap, 0, 1);
  const lat = a[1] + (b[1] - a[1]) * f, lng = a[2] + (b[2] - a[2]) * f;
  // الاتجاه: من نقطة قبل إلى نقطة بعد لتجنب الاهتزاز
  const pa = p[Math.max(0, i - 2)], pb = p[Math.min(p.length - 1, i + 3)];
  const heading = hav({ lat: pa[1], lng: pa[2] }, { lat: pb[1], lng: pb[2] }) > 6 ? bearing({ lat: pa[1], lng: pa[2] }, { lat: pb[1], lng: pb[2] }) : null;
  return { i, lat, lng, heading, kmh: a[3] + (b[3] - a[3]) * f, km: R.cumKm[i] + (R.cumKm[Math.min(i + 1, p.length - 1)] - R.cumKm[i]) * f };
}

function render(force) {
  if (!R || R.pts.length < 2) return;
  const s = stateAt(R.t);
  const w = store.worker(R.wid);
  MV.moveWorker('__replay', { lat: s.lat, lng: s.lng, heading: s.heading != null ? s.heading : undefined, speed: s.kmh / 3.6 });
  el.clock.textContent = hhmmss(R.t * 1000);
  el.clockSub.textContent = 'مضى ' + fmtDur(R.t - R.t0) + ' من ' + fmtDur(R.t1 - R.t0);
  el.sl.value = Math.round(((R.t - R.t0) / Math.max(1, R.t1 - R.t0)) * 1000);
  const now = performance.now();
  if (force || now - R.lastDraw > 200) { R.lastDraw = now; MV.setTrailDone(R.pts.slice(0, s.i + 1).concat([[R.t, s.lat, s.lng]])); }
  const stopsDone = R.stops.filter((x) => x.to / 1000 <= R.t).length;
  const salesDone = R.sales.filter((x) => x.ts / 1000 <= R.t);
  setStats(s.km, s.kmh, stopsDone, salesDone.length);
  // حدث البيع الأخير
  const k = salesDone.length - 1;
  if (k >= 0 && k !== R.lastEv && R.t - salesDone[k].ts / 1000 < 25 * Math.max(1, R.speed / 20)) {
    R.lastEv = k; const sale = salesDone[k]; const sh = store.shop(sale.shopId);
    el.ev.hidden = false; el.ev.innerHTML = `${ic('receipt')}<div><b>${esc(sh ? sh.name : 'بيع')}</b><small>${hhmm(sale.ts)} · ${esc(communeName(sale.commune))}</small></div><em>${ui.m(sale.total)}</em>`;
    clearTimeout(R.evT); R.evT = setTimeout(() => (el.ev.hidden = true), 4500);
  }
  if (w) { /* مرجع للّون فقط */ }
}
function setStats(km, kmh, stops, sales) {
  const q = (k) => root.querySelector(`[data-k=${k}]`);
  q('km').textContent = km.toFixed(1) + ' كم'; q('sp').textContent = Math.round(kmh) + ' كم/س'; q('stops').textContent = stops; q('sales').textContent = sales;
}

function loop(ts) {
  raf = requestAnimationFrame(loop);
  if (!R || !R.playing) return;
  const dt = Math.min(0.1, (ts - (R.last || ts)) / 1000); R.last = ts;
  R.t += dt * R.speed;
  if (R.t >= R.t1) { R.t = R.t1; pause(); }
  render();
}
function toggle() { R.playing ? pause() : play(); }
function play() { if (R.pts.length < 2) return; if (R.t >= R.t1 - 1) R.t = R.t0; R.playing = true; R.last = 0; el.play.innerHTML = ic('pause'); applyCam(); cancelAnimationFrame(raf); raf = requestAnimationFrame(loop); }
function pause() { if (R) R.playing = false; if (el.play) el.play.innerHTML = ic('play'); }
function seek(t) { R.t = clamp(t, R.t0, R.t1); render(true); }
function applyCam() {
  if (!R) return;
  if (R.chase && R.playing) MV.follow('__replay', { pitch: 58, zoom: 16.4, speedZoom: false });
  else if (MV.following()) MV.follow(null);
  root.querySelector('[data-cam]').classList.toggle('on', R.chase);
}

export function stop() {
  if (!R) return;
  cancelAnimationFrame(raf); MV.follow(null); MV.clearOverlays();
  R = null; root.hidden = true;
  document.body.classList.remove('replay-on');
  if (cb.stop) cb.stop();
}
