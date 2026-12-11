/* الملاحة بأسلوب الألعاب (تصميم أصلي): كاميرا مطاردة، مسار متوهّج، بطاقة منعطف، رادار، عدّاد سرعة، صوت عربي.
   المصدر: أحد العمال (مباشر/تجريبي) أو موقعي الحقيقي عبر GPS بعد تنعيمه بمرشح كالمان. */
import * as MV from './map.js';
import * as store from './store.js';
import { getRoute, spoken } from './route.js';
import { ic, maneuverIcon } from './icons.js';
import { hav, bearing, snapToLine, sliceLine, fmtDist, fmtDur, hhmm, clamp, esc, GpsFilter, localXY } from './util.js';

let root = null, el = {};
let N = null; // جلسة الملاحة
let radarT = 0, rafId = 0;
let watchId = null;
let meFix = null;
const filter = new GpsFilter({ q: 3, maxAcc: 60 });
const listeners = {};
export const onEvent = (k, f) => (listeners[k] = f);
const fire = (k, a) => listeners[k] && listeners[k](a);

export const isActive = () => !!N;
export const session = () => N;
export const meEntry = () => (N && N.src === 'me' && meFix ? { id: '__me', n: 'أنا', name: 'موقعي', color: '#F4F0FF', lat: meFix.lat, lng: meFix.lng, heading: meFix.heading, speed: meFix.speed, moving: meFix.speed > 1, tag: 'أنا' } : null);

const COMPASS = ['ش', 'ش‌ق', 'شرق', 'ج‌ق', 'ج', 'ج‌غ', 'غرب', 'ش‌غ'];

export function mount(container) {
  root = container;
  root.innerHTML = `
  <div class="hud-top">
    <div class="man"><div class="man-ic"></div><div class="man-body"><div class="man-dist">—</div><div class="man-text">جارٍ حساب المسار…</div><div class="man-street"></div></div></div>
    <div class="man-next" hidden></div>
  </div>
  <div class="hud-tools">
    <button class="hb" data-h="exit" aria-label="إنهاء الملاحة">${ic('close')}</button>
    <button class="hb" data-h="voice" aria-label="الصوت">${ic('mute')}</button>
    <button class="hb" data-h="pitch" aria-label="زاوية الكاميرا">${ic('cube')}</button>
    <button class="hb" data-h="recenter" aria-label="إعادة التمركز">${ic('locate')}</button>
  </div>
  <canvas class="radar" width="150" height="150" aria-label="رادار"></canvas>
  <div class="speedo"><b>0</b><span>كم/س</span><i class="hdg">ش</i></div>
  <div class="trip">
    <div class="trip-main"><div class="trip-eta"><small>الوصول</small><b>—</b></div><div class="trip-sep"></div><div class="trip-d"><small>المسافة</small><b>—</b></div><div class="trip-sep"></div><div class="trip-t"><small>المدة</small><b>—</b></div></div>
    <div class="trip-dest"><span class="trip-who"></span><span class="trip-name"></span></div>
    <div class="trip-bar"><i></i></div>
  </div>`;
  el = {
    manIc: root.querySelector('.man-ic'), manDist: root.querySelector('.man-dist'), manText: root.querySelector('.man-text'), manStreet: root.querySelector('.man-street'), next: root.querySelector('.man-next'),
    radar: root.querySelector('.radar'), speed: root.querySelector('.speedo b'), hdg: root.querySelector('.speedo .hdg'),
    eta: root.querySelector('.trip-eta b'), dist: root.querySelector('.trip-d b'), dur: root.querySelector('.trip-t b'), who: root.querySelector('.trip-who'), name: root.querySelector('.trip-name'), bar: root.querySelector('.trip-bar i'),
    voice: root.querySelector('[data-h=voice]'), pitch: root.querySelector('[data-h=pitch]'),
  };
  root.addEventListener('click', (e) => {
    const b = e.target.closest('[data-h]'); if (!b) return;
    const a = b.dataset.h;
    if (a === 'exit') stop();
    else if (a === 'voice') toggleVoice();
    else if (a === 'pitch') { cyclePitch(); }
    else if (a === 'recenter') recenter();
  });
  store.on('live', ({ workerId, fix }) => { if (N && N.src === 'worker' && N.wid === workerId) onFix(fix); });
  store.on('change', (scope) => { if (N && N.src === 'worker' && (scope === 'tasks' || scope === 'all')) checkTarget(); });
  setInterval(() => { if (N) render(); }, 1000);
}

/* ---------- بدء وإنهاء ---------- */
/** src: 'worker' (wid) أو 'me'. dest اختيارية: {lat,lng,name,shopId} وإلا فالمحطة التالية في خطة اليوم. */
export async function start({ src = 'worker', wid, dest = null }) {
  stop(true);
  const S = store.settings();
  N = { src, wid, dest, route: null, along: 0, off: 0, lastReroute: 0, spoken: {}, fix: null, state: 'routing', voice: !!S.voice, pitchMode: 0, arrivedAt: 0, resolving: false, auto: !dest };
  root.hidden = false;
  document.body.classList.add('nav-on');
  setVoiceIcon();
  if (src === 'me') {
    if (!navigator.geolocation) { fire('toast', 'المتصفح لا يدعم تحديد الموقع'); stop(); return false; }
    filter.reset();
    watchId = navigator.geolocation.watchPosition((p) => {
      const f = filter.update(p.coords.latitude, p.coords.longitude, p.coords.accuracy, p.timestamp, p.coords.speed, p.coords.heading);
      if (!f) return;
      meFix = { lat: f.lat, lng: f.lng, speed: f.speed || 0, heading: f.heading != null ? f.heading : meFix ? meFix.heading : 0, acc: f.acc, ts: p.timestamp };
      MV.setMe(null);
      fire('me', meFix);
      onFix(meFix);
    }, (err) => fire('toast', err.code === 1 ? 'تم رفض إذن الموقع' : 'تعذّر تحديد موقعك'), { enableHighAccuracy: true, maximumAge: 1000, timeout: 20000 });
  } else {
    const l = store.liveOf(wid);
    if (l) N.fix = { lat: l.lat, lng: l.lng, speed: l.speed, heading: l.heading, ts: l.ts };
  }
  MV.follow(src === 'me' ? '__me' : wid, { pitch: 62, zoom: 17.2 });
  rafId = requestAnimationFrame(radarLoop);
  if (src === 'worker') await checkTarget(); else if (dest) await plan();
  render();
  return true;
}

export function stop(silent) {
  if (watchId != null) { navigator.geolocation.clearWatch(watchId); watchId = null; }
  cancelAnimationFrame(rafId);
  if (N) { MV.follow(null); MV.setRoute(null); MV.setNextLine(null); try { speechSynthesis.cancel(); } catch (e) { /* */ } }
  const had = !!N;
  N = null; meFix = null;
  if (root) root.hidden = true;
  document.body.classList.remove('nav-on');
  if (had && !silent) fire('stop');
}

/* ---------- الهدف والمسار ---------- */
async function checkTarget() {
  if (!N || N.src !== 'worker' || !N.auto) { if (N && !N.route && N.dest) await plan(); return; }
  const day = store.todayKey();
  const t = store.tasksOf(day, N.wid).find((x) => x.status === 'todo');
  const sh = t && store.shop(t.shopId);
  const cur = N.dest && N.dest.shopId;
  if (!sh) { N.dest = null; N.route = null; N.state = 'idle'; MV.setRoute(null); MV.setNextLine(null); render(); return; }
  if (cur !== sh.id) { N.dest = { lat: sh.lat, lng: sh.lng, name: sh.name, shopId: sh.id }; await plan(); }
}

async function plan() {
  if (!N || !N.dest || N.resolving) return;
  const from = N.fix || (N.src === 'me' ? meFix : null);
  if (!from) { N.state = 'waiting'; render(); return; }
  N.resolving = true; N.state = 'routing'; render();
  const rt = await getRoute([{ lat: from.lat, lng: from.lng }, { lat: N.dest.lat, lng: N.dest.lng }]);
  N.resolving = false;
  if (!N) return;
  N.route = rt; N.along = 0; N.off = 0; N.spoken = {}; N.state = 'driving'; N.lastReroute = Date.now(); N.lastDraw = -99;
  MV.setRoute(rt.coords); MV.setRoutePassed(null);
  MV.setNextLine(null);
  if (rt.source === 'line') fire('toast', 'تعذّر الاتصال بخدمة الطرق — خط مستقيم فقط');
  render();
}

export function onFix(fix) {
  if (!N) return;
  const first = !N.fix;
  N.fix = { lat: fix.lat, lng: fix.lng, speed: fix.speed || 0, heading: fix.heading, ts: fix.ts || Date.now() };
  if (!N.route) { if (N.dest && (first || N.state === 'waiting')) plan(); return; }
  const rt = N.route;
  const sn = snapToLine(rt.coords, rt.cum, N.fix);
  if (!sn) return;
  N.snap = sn;
  if (sn.offset > 45) {
    N.off++;
    if (N.off >= 3 && Date.now() - N.lastReroute > 12000 && !N.resolving) { N.route = null; fire('toast', 'انحرف عن المسار — إعادة الحساب'); plan(); return; }
  } else N.off = 0;
  N.along = Math.max(N.along - 5, sn.along);
  // رسم الجزء الباقي والمقطوع بحدود معقولة من التحديثات
  if (Math.abs(N.along - (N.lastDraw || 0)) > 6) {
    N.lastDraw = N.along;
    MV.setRoute(sliceLine(rt.coords, rt.cum, N.along, rt.dist));
    MV.setRoutePassed(sliceLine(rt.coords, rt.cum, 0, N.along));
  }
  if (rt.dist - N.along < 28 && N.state === 'driving') {
    N.state = 'arrived'; N.arrivedAt = Date.now();
    say('وصلت إلى ' + (N.dest.name || 'وجهتك'));
    if (N.auto) setTimeout(() => { if (N && N.state === 'arrived') { N.dest = null; N.route = null; checkTarget(); } }, 9000);
  }
  voiceStep();
}

/* ---------- العرض ---------- */
function upcoming() {
  const rt = N.route; if (!rt) return null;
  const steps = rt.steps;
  for (let i = 0; i < steps.length; i++) if (steps[i].type !== 'depart' && steps[i].along > N.along + 4) return { step: steps[i], idx: i, dist: steps[i].along - N.along };
  const last = steps[steps.length - 1];
  return { step: last, idx: steps.length - 1, dist: Math.max(0, rt.dist - N.along) };
}

function render() {
  if (!N || !el.manDist) return;
  const w = N.src === 'worker' ? store.worker(N.wid) : null;
  el.who.textContent = N.src === 'me' ? 'أنت' : w ? w.name : '';
  const fix = N.fix;
  const kmh = fix ? Math.round((fix.speed || 0) * 3.6) : 0;
  el.speed.textContent = kmh;
  el.speed.parentElement.classList.toggle('fast', kmh > 70);
  if (fix && fix.heading != null) el.hdg.textContent = COMPASS[Math.round(fix.heading / 45) % 8] + ' · ' + Math.round(fix.heading);
  if (!N.dest && N.src === 'worker') { setMan('m_arrive', '', 'لا توجد محطات متبقية', 'أنهى ' + (w ? w.name : 'العامل') + ' خطة اليوم'); el.name.textContent = '—'; setTrip(null); return; }
  if (N.state === 'waiting') { setMan('m_depart', '', 'بانتظار إشارة GPS…', ''); return; }
  if (N.state === 'routing' || !N.route) { setMan('m_depart', '', 'جارٍ حساب المسار…', ''); el.name.textContent = N.dest ? N.dest.name : ''; return; }
  if (N.state === 'arrived') { setMan('m_arrive', '', 'وصل إلى الوجهة', N.dest.name || ''); setTrip(0); return; }
  const u = upcoming();
  const s = u.step;
  const farArrive = s.type === 'arrive' && u.dist > 45;
  setMan(farArrive ? 'm_straight' : maneuverIcon(s.type, s.modifier), fmtDist(u.dist), farArrive ? 'تابع حتى الوصول' : s.text, farArrive ? N.dest.name || '' : s.name && !s.text.includes(s.name) ? s.name : '');
  const after = N.route.steps[u.idx + 1];
  if (after && after.type !== 'arrive') { el.next.hidden = false; el.next.innerHTML = `<span>ثم</span>${ic(maneuverIcon(after.type, after.modifier))}<em>${esc(after.short)}</em>`; } else el.next.hidden = true;
  setTrip(N.route.dist - N.along);
  const a = el.manDist.parentElement.parentElement; a.classList.toggle('imminent', u.dist < 120);
}
function setMan(icon, dist, text, street) {
  el.manIc.innerHTML = ic(icon);
  el.manDist.textContent = dist || '';
  el.manDist.style.display = dist ? '' : 'none';
  el.manText.textContent = text;
  el.manStreet.textContent = street || '';
}
function setTrip(rem) {
  const rt = N && N.route;
  el.name.textContent = N && N.dest ? N.dest.name || '' : '';
  if (rem == null || !rt) { el.eta.textContent = el.dist.textContent = el.dur.textContent = '—'; el.bar.style.width = '0'; return; }
  const sec = rt.dur * (rem / Math.max(1, rt.dist));
  el.eta.textContent = hhmm(Date.now() + sec * 1000);
  el.dist.textContent = fmtDist(rem);
  el.dur.textContent = fmtDur(sec);
  el.bar.style.width = clamp((1 - rem / Math.max(1, rt.dist)) * 100, 0, 100) + '%';
}

/* ---------- الصوت ---------- */
function say(text) {
  if (!N || !N.voice) return;
  try { speechSynthesis.cancel(); const u = new SpeechSynthesisUtterance(text); u.lang = 'ar-SA'; u.rate = 1; speechSynthesis.speak(u); } catch (e) { /* غير مدعوم */ }
}
function voiceStep() {
  if (!N || !N.voice || !N.route || N.state !== 'driving') return;
  const u = upcoming(); if (!u || u.step.type === 'depart') return;
  const key = u.idx;
  const sp = (N.spoken[key] = N.spoken[key] || {});
  const band = u.dist < 35 ? 0 : u.dist < 130 ? 1 : u.dist < 420 ? 2 : -1;
  if (band >= 0 && !sp[band]) { sp[band] = true; say(spoken(u.step, band === 0 ? 0 : u.dist)); }
}
function toggleVoice() { if (!N) return; N.voice = !N.voice; store.updateSettings({ voice: N.voice }); setVoiceIcon(); if (N.voice) say('تم تفعيل الإرشاد الصوتي'); else try { speechSynthesis.cancel(); } catch (e) { /* */ } }
function setVoiceIcon() { if (el.voice) { el.voice.innerHTML = ic(N && N.voice ? 'volume' : 'mute'); el.voice.classList.toggle('on', !!(N && N.voice)); } }
const PITCHES = [{ p: 62, z: 17.2, i: 'cube' }, { p: 0, z: 16.2, i: 'map' }, { p: 74, z: 17.9, i: 'cube' }];
function cyclePitch() { if (!N) return; N.pitchMode = (N.pitchMode + 1) % PITCHES.length; const m = PITCHES[N.pitchMode]; MV.setCamPitch(m.p); MV.setCamZoom(m.z); if (!MV.following()) recenter(); }
function recenter() { if (!N) return; const m = PITCHES[N.pitchMode]; MV.follow(N.src === 'me' ? '__me' : N.wid, { pitch: m.p, zoom: m.z }); fire('recenter'); }
export function userMoved() { fire('detached'); }

/* ---------- الرادار ---------- */
function radarLoop(t) {
  rafId = requestAnimationFrame(radarLoop);
  if (t - radarT < 50) return;
  radarT = t;
  drawRadar(t);
}

function drawRadar(t) {
  const c = el.radar; if (!c || !N) return;
  const dpr = Math.min(2, window.devicePixelRatio || 1);
  const sz = c.clientWidth || 150;
  if (c.width !== sz * dpr) { c.width = c.height = sz * dpr; }
  const g = c.getContext('2d');
  g.setTransform(dpr, 0, 0, dpr, 0, 0);
  g.clearRect(0, 0, sz, sz);
  const cx = sz / 2, cy = sz / 2, R = sz / 2 - 3;
  const fix = N.fix || (meFix);
  const kmh = fix ? (fix.speed || 0) * 3.6 : 0;
  const range = kmh > 45 ? 1200 : kmh > 18 ? 700 : 380; // نصف قطر الرادار بالمتر
  const k = R / range;
  const h = ((fix && fix.heading) || 0) * Math.PI / 180;
  const ch = Math.cos(h), sh = Math.sin(h);
  const to = (p) => { const o = localXY(p, fix); return { x: cx + (o.x * ch - o.y * sh) * k, y: cy - (o.x * sh + o.y * ch) * k }; };

  g.save();
  g.beginPath(); g.arc(cx, cy, R, 0, 7); g.clip();
  const bg = g.createRadialGradient(cx, cy, 0, cx, cy, R); bg.addColorStop(0, '#1b1330'); bg.addColorStop(1, '#0a0612');
  g.fillStyle = bg; g.fillRect(0, 0, sz, sz);
  g.strokeStyle = 'rgba(167,139,250,.18)'; g.lineWidth = 1;
  for (const f of [1 / 3, 2 / 3]) { g.beginPath(); g.arc(cx, cy, R * f, 0, 7); g.stroke(); }
  g.beginPath(); g.moveTo(cx, cy - R); g.lineTo(cx, cy + R); g.moveTo(cx - R, cy); g.lineTo(cx + R, cy); g.stroke();
  if (fix) {
    // المسار المتبقي
    if (N.route && N.state === 'driving') {
      const pts = sliceLine(N.route.coords, N.route.cum, N.along, Math.min(N.route.dist, N.along + range * 1.6));
      g.lineWidth = 3.2; g.lineJoin = 'round'; g.lineCap = 'round';
      g.strokeStyle = 'rgba(192,132,252,.35)'; g.beginPath(); pts.forEach((q, i) => { const p = to({ lat: q[1], lng: q[0] }); i ? g.lineTo(p.x, p.y) : g.moveTo(p.x, p.y); }); g.lineWidth = 7; g.stroke();
      g.strokeStyle = '#E9D5FF'; g.lineWidth = 2.4; g.stroke();
    }
    // المحلات القريبة
    const S = store.get();
    g.fillStyle = 'rgba(196,181,253,.8)';
    for (const s of S.shops) { if (hav(fix, s) > range * 1.2) continue; const p = to(s); g.beginPath(); g.arc(p.x, p.y, 2, 0, 7); g.fill(); }
    // عمال آخرون
    for (const w of S.workers) {
      if (N.src === 'worker' && w.id === N.wid) continue;
      const l = S.live[w.id]; if (!l || hav(fix, l) > range * 1.4) continue;
      const p = to(l); g.fillStyle = w.color; g.beginPath(); g.arc(p.x, p.y, 4, 0, 7); g.fill(); g.strokeStyle = '#0a0612'; g.lineWidth = 1.5; g.stroke();
    }
    // الوجهة (تُثبَّت على الحافة إن كانت خارج المدى)
    if (N.dest) {
      let p = to(N.dest); const dx = p.x - cx, dy = p.y - cy, d = Math.hypot(dx, dy);
      const out = d > R - 7; if (out) { p = { x: cx + (dx / d) * (R - 7), y: cy + (dy / d) * (R - 7) }; }
      g.fillStyle = '#F59E0B'; g.strokeStyle = '#0a0612'; g.lineWidth = 1.5;
      g.beginPath(); if (out) { const a = Math.atan2(dy, dx); g.moveTo(p.x + Math.cos(a) * 6, p.y + Math.sin(a) * 6); g.lineTo(p.x + Math.cos(a + 2.5) * 6, p.y + Math.sin(a + 2.5) * 6); g.lineTo(p.x + Math.cos(a - 2.5) * 6, p.y + Math.sin(a - 2.5) * 6); g.closePath(); } else g.arc(p.x, p.y, 5, 0, 7);
      g.fill(); g.stroke();
    }
  }
  // مسح الرادار
  const sw = (t / 1800) % (Math.PI * 2);
  const sg = g.createConicGradient ? g.createConicGradient(sw, cx, cy) : null;
  if (sg) { sg.addColorStop(0, 'rgba(192,132,252,0)'); sg.addColorStop(0.9, 'rgba(192,132,252,0)'); sg.addColorStop(1, 'rgba(192,132,252,.28)'); g.fillStyle = sg; g.fillRect(0, 0, sz, sz); }
  g.restore();
  // الحافة والشمال
  g.strokeStyle = 'rgba(196,181,253,.55)'; g.lineWidth = 2; g.beginPath(); g.arc(cx, cy, R, 0, 7); g.stroke();
  const nx = cx + Math.sin(-h) * (R - 9), ny = cy - Math.cos(-h) * (R - 9);
  g.fillStyle = '#F472B6'; g.font = '700 10px "Readex Pro", sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('N', nx, ny);
  // سهم المركز
  g.fillStyle = '#fff'; g.strokeStyle = '#7C3AED'; g.lineWidth = 2;
  g.beginPath(); g.moveTo(cx, cy - 8); g.lineTo(cx + 6, cy + 7); g.lineTo(cx, cy + 3.5); g.lineTo(cx - 6, cy + 7); g.closePath(); g.stroke(); g.fill();
  g.fillStyle = 'rgba(196,181,253,.75)'; g.font = '600 9px "Readex Pro", sans-serif'; g.fillText(range >= 1000 ? (range / 1000).toFixed(1) + ' كم' : range + ' م', cx, cy + R - 12);
}

export { bearing };
