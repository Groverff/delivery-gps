/* محاكي العمال (وضع تجريبي): يحرّك عمال demo على الطرق (OSRM عند توفر الإنترنت) ويسجّل مبيعات.
   يستعمل نفس مدخل store.pushFix الذي سيستعمله تطبيق العامل الحقيقي لاحقًا. */
import * as store from './store.js';
import { getRoute } from './route.js';
import { pointAt, bearing, rng, hav } from './util.js';
import { genSale } from './seed.js';

const agents = new Map();
let timer = null;
const r = rng(Date.now() & 0xffff);

function ensure(w) {
  let a = agents.get(w.id);
  if (!a) {
    const l = store.liveOf(w.id);
    const depot = store.settings().depot;
    a = { id: w.id, pos: l ? { lat: l.lat, lng: l.lng } : depot ? { lat: depot.lat, lng: depot.lng } : null, heading: l && l.heading != null ? l.heading : 0, state: 'idle', route: null, along: 0, task: null, until: 0, lastPush: 0, kmh: 34, busy: false };
    agents.set(w.id, a);
  }
  return a;
}

function nextTask(w) {
  const day = store.todayKey();
  return store.tasksOf(day, w.id).find((t) => t.status === 'todo') || null;
}

function push(a, speed, state) {
  a.lastPush = Date.now();
  store.pushFix(a.id, { lat: a.pos.lat, lng: a.pos.lng, speed, heading: a.heading, acc: 5 + Math.round(r() * 5), state });
}

function finishVisit(w, a) {
  const sh = store.shop(a.task.shopId);
  const S = store.get();
  const day = store.todayKey();
  if (sh) {
    // إعادة تعبئة السيارة من المستودع عند النقص (تبسيط للمحاكي)
    const van = store.vanOf(w.id);
    for (const p of S.products) if ((van[p.id] || 0) < 25 && p.stock >= 60) store.loadVan(w.id, p.id, 60);
    const g = genSale(w, sh, Date.now(), r, store.vanOf(w.id));
    if (g.lines.length) store.recordSale({ workerId: w.id, shopId: sh.id, lines: g.lines, paid: g.paid, lat: sh.lat, lng: sh.lng });
  }
  store.setTaskStatus(day, w.id, a.task.id, 'done');
  a.task = null; a.route = null; a.state = 'idle';
}

function step(w, a, dt, speedMul) {
  const now = Date.now();
  if (!a.pos) return;
  if (a.state === 'idle') {
    const t = nextTask(w);
    if (!t) { a.state = 'done'; return; }
    const sh = store.shop(t.shopId);
    if (!sh) { store.setTaskStatus(store.todayKey(), w.id, t.id, 'skipped'); return; }
    a.task = t; a.state = 'routing'; a.busy = true;
    getRoute([a.pos, { lat: sh.lat, lng: sh.lng }]).then((rt) => {
      a.route = rt; a.along = 0; a.state = 'driving'; a.busy = false;
    });
    return;
  }
  if (a.state === 'driving' && a.route) {
    const total = a.route.dist;
    const remain = total - a.along;
    const target = remain < 90 ? 12 : remain < 250 ? 24 : 30 + 14 * Math.sin(now / 9000 + w.name.length);
    a.kmh += (target - a.kmh) * Math.min(1, dt * 0.8);
    a.along += (a.kmh / 3.6) * dt * speedMul;
    if (a.along >= total - 4) {
      const sh = store.shop(a.task.shopId);
      a.pos = { lat: sh.lat, lng: sh.lng }; a.state = 'visiting';
      a.until = now + (45000 + r() * 45000) / speedMul;
      push(a, 0, 'visiting');
      return;
    }
    const p = pointAt(a.route.coords, a.route.cum, a.along);
    const ahead = pointAt(a.route.coords, a.route.cum, Math.min(total, a.along + 18));
    if (hav(p, ahead) > 3) a.heading = bearing(p, ahead);
    a.pos = { lat: p.lat, lng: p.lng };
    if (now - a.lastPush >= 2000) push(a, a.kmh / 3.6, 'driving');
    return;
  }
  if (a.state === 'visiting') {
    if (now >= a.until) { finishVisit(w, a); return; }
    if (now - a.lastPush >= 5000) push(a, 0, 'visiting');
    return;
  }
  if (a.state === 'done' && now - a.lastPush >= 20000) push(a, 0, 'done');
}

let last = Date.now();
function tick() {
  const S = store.get();
  const now = Date.now();
  const dt = Math.min(2, (now - last) / 1000);
  last = now;
  if (!S.settings.sim) return;
  const mul = S.settings.simSpeed || 1;
  for (const w of S.workers) {
    if (!w.active || !w.simulate) continue;
    step(w, ensure(w), dt, mul);
  }
}

export function startSim() { if (timer) return; last = Date.now(); timer = setInterval(tick, 1000); }
export function stopSim() { clearInterval(timer); timer = null; }
export const simAgent = (wid) => agents.get(wid) || null;
export const resetSim = () => agents.clear();
