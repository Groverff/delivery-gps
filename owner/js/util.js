/* مركز القيادة — دوال مساعدة نقية (تعمل في المتصفح وفي Node للاختبار) */
const R = 6371000;
const rad = (d) => (d * Math.PI) / 180;
const deg = (r) => (r * 180) / Math.PI;

export const esc = (s) =>
  String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

export const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
export const round2 = (v) => Math.round(v * 100) / 100;
export const sum = (arr, f) => arr.reduce((a, x) => a + (f ? +f(x) || 0 : +x || 0), 0);
export const uid = (p = 'x') => p + Math.random().toString(36).slice(2, 8) + Date.now().toString(36).slice(-3);

/* ---------- جغرافيا ---------- */
export const hav = (a, b) => {
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const s = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(s)));
};

export const bearing = (a, b) => {
  const y = Math.sin(rad(b.lng - a.lng)) * Math.cos(rad(b.lat));
  const x = Math.cos(rad(a.lat)) * Math.sin(rad(b.lat)) - Math.sin(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.cos(rad(b.lng - a.lng));
  return (deg(Math.atan2(y, x)) + 360) % 360;
};

/** أقصر فرق بين زاويتين (-180..180) */
export const angleDiff = (a, b) => ((((b - a) % 360) + 540) % 360) - 180;
/** استيفاء زاوي */
export const lerpAngle = (a, b, t) => (a + angleDiff(a, b) * t + 360) % 360;

/** نقطة على مسافة d (م) واتجاه brg من نقطة */
export const destination = (p, brg, d) => {
  const δ = d / R;
  const θ = rad(brg);
  const φ1 = rad(p.lat);
  const λ1 = rad(p.lng);
  const φ2 = Math.asin(Math.sin(φ1) * Math.cos(δ) + Math.cos(φ1) * Math.sin(δ) * Math.cos(θ));
  const λ2 = λ1 + Math.atan2(Math.sin(θ) * Math.sin(δ) * Math.cos(φ1), Math.cos(δ) - Math.sin(φ1) * Math.sin(φ2));
  return { lat: deg(φ2), lng: ((deg(λ2) + 540) % 360) - 180 };
};

/** إسقاط إلى إحداثيات محلية بالمتر حول نقطة مرجعية */
const toXY = (p, o) => ({ x: rad(p.lng - o.lng) * R * Math.cos(rad(o.lat)), y: rad(p.lat - o.lat) * R });
export const localXY = toXY;

/** أطوال تراكمية لخط [[lng,lat],...] */
export function cumLengths(line) {
  const out = [0];
  for (let i = 1; i < line.length; i++) out.push(out[i - 1] + hav({ lat: line[i - 1][1], lng: line[i - 1][0] }, { lat: line[i][1], lng: line[i][0] }));
  return out;
}

/**
 * أقرب نقطة على الخط. يعيد { along, offset, idx, point:{lat,lng} }
 * along = المسافة من بداية الخط حتى النقطة المسقطة، offset = البعد العمودي بالمتر.
 */
export function snapToLine(line, cum, p) {
  let best = null;
  for (let i = 0; i < line.length - 1; i++) {
    const a = { lat: line[i][1], lng: line[i][0] };
    const b = { lat: line[i + 1][1], lng: line[i + 1][0] };
    const A = { x: 0, y: 0 };
    const B = toXY(b, a);
    const P = toXY(p, a);
    const len2 = B.x * B.x + B.y * B.y;
    let t = len2 > 0 ? (P.x * B.x + P.y * B.y) / len2 : 0;
    t = clamp(t, 0, 1);
    const dx = P.x - B.x * t;
    const dy = P.y - B.y * t;
    const off = Math.hypot(dx, dy);
    if (!best || off < best.offset) {
      best = { offset: off, idx: i, t, point: { lat: a.lat + (b.lat - a.lat) * t, lng: a.lng + (b.lng - a.lng) * t }, along: cum[i] + Math.sqrt(len2) * t };
    }
  }
  return best;
}

/** نقطة على الخط عند مسافة along */
export function pointAt(line, cum, along) {
  if (!line.length) return null;
  if (along <= 0) return { lat: line[0][1], lng: line[0][0], idx: 0 };
  const total = cum[cum.length - 1];
  if (along >= total) return { lat: line[line.length - 1][1], lng: line[line.length - 1][0], idx: line.length - 2 };
  let i = 1;
  while (i < cum.length && cum[i] < along) i++;
  const seg = cum[i] - cum[i - 1] || 1;
  const t = (along - cum[i - 1]) / seg;
  return { lat: line[i - 1][1] + (line[i][1] - line[i - 1][1]) * t, lng: line[i - 1][0] + (line[i][0] - line[i - 1][0]) * t, idx: i - 1 };
}

/** جزء من الخط بين مسافتين */
export function sliceLine(line, cum, from, to) {
  const out = [];
  const a = pointAt(line, cum, from);
  const b = pointAt(line, cum, to);
  if (!a || !b) return out;
  out.push([a.lng, a.lat]);
  for (let i = 0; i < line.length; i++) if (cum[i] > from && cum[i] < to) out.push(line[i]);
  out.push([b.lng, b.lat]);
  return out;
}

/** تبسيط دوغلاس-بوكر (إحداثيات [lng,lat]) بتسامح بالدرجات */
export function simplify(pts, tol) {
  if (pts.length < 4) return pts;
  const t2 = tol * tol;
  const keep = new Uint8Array(pts.length);
  keep[0] = keep[pts.length - 1] = 1;
  const stack = [[0, pts.length - 1]];
  const sq = (p, a, b) => {
    let x = a[0], y = a[1], dx = b[0] - x, dy = b[1] - y;
    if (dx || dy) {
      const t = ((p[0] - x) * dx + (p[1] - y) * dy) / (dx * dx + dy * dy);
      if (t > 1) { x = b[0]; y = b[1]; } else if (t > 0) { x += dx * t; y += dy * t; }
    }
    dx = p[0] - x; dy = p[1] - y;
    return dx * dx + dy * dy;
  };
  while (stack.length) {
    const [f, l] = stack.pop();
    let md = t2, mi = -1;
    for (let i = f + 1; i < l; i++) {
      const d = sq(pts[i], pts[f], pts[l]);
      if (d > md) { md = d; mi = i; }
    }
    if (mi > -1) { keep[mi] = 1; stack.push([f, mi], [mi, l]); }
  }
  return pts.filter((_, i) => keep[i]);
}

/** نقطة داخل مضلع GeoJSON (Polygon / MultiPolygon) */
export function pointInRing(x, y, ring) {
  let inside = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const xi = ring[i][0], yi = ring[i][1], xj = ring[j][0], yj = ring[j][1];
    if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}
export function pointInPolygon(lng, lat, geom) {
  const polys = geom.type === 'Polygon' ? [geom.coordinates] : geom.type === 'MultiPolygon' ? geom.coordinates : [];
  for (const rings of polys) {
    if (!pointInRing(lng, lat, rings[0])) continue;
    let hole = false;
    for (let k = 1; k < rings.length; k++) if (pointInRing(lng, lat, rings[k])) { hole = true; break; }
    if (!hole) return true;
  }
  return false;
}
export function geomBBox(geom) {
  let w = 180, s = 90, e = -180, n = -90;
  const polys = geom.type === 'Polygon' ? [geom.coordinates] : geom.coordinates;
  for (const rings of polys) for (const [x, y] of rings[0]) { if (x < w) w = x; if (x > e) e = x; if (y < s) s = y; if (y > n) n = y; }
  return [w, s, e, n];
}
/** مركز ثقل تقريبي لأكبر حلقة */
export function geomCentroid(geom) {
  const polys = geom.type === 'Polygon' ? [geom.coordinates] : geom.coordinates;
  let best = null, ba = -1;
  for (const rings of polys) {
    const r = rings[0];
    let a = 0, cx = 0, cy = 0;
    for (let i = 0, j = r.length - 1; i < r.length; j = i++) {
      const f = r[j][0] * r[i][1] - r[i][0] * r[j][1];
      a += f; cx += (r[j][0] + r[i][0]) * f; cy += (r[j][1] + r[i][1]) * f;
    }
    a /= 2;
    if (Math.abs(a) > ba && a !== 0) { ba = Math.abs(a); best = [cx / (6 * a), cy / (6 * a)]; }
  }
  return best ? { lng: best[0], lat: best[1] } : null;
}

/* ---------- مرشح كالمان لتنعيم GPS ---------- */
export class GpsFilter {
  /** q: ضجيج العملية (م/ث)، maxAcc: نتجاهل القراءات الأسوأ من هذه الدقة */
  constructor({ q = 3, maxAcc = 60, maxSpeed = 45 } = {}) {
    this.q = q; this.maxAcc = maxAcc; this.maxSpeed = maxSpeed;
    this.reset();
  }
  reset() { this.lat = null; this.lng = null; this.var = -1; this.t = 0; this.speed = 0; this.heading = null; this.rejected = 0; }
  /** يعيد null إذا رُفضت القراءة، وإلا {lat,lng,speed,heading,acc} */
  update(lat, lng, acc, ts, rawSpeed, rawHeading) {
    acc = Math.max(acc || 15, 3);
    if (acc > this.maxAcc && this.var >= 0) { this.rejected++; return null; }
    if (this.var < 0) {
      this.lat = lat; this.lng = lng; this.var = acc * acc; this.t = ts;
      this.speed = rawSpeed || 0; this.heading = rawHeading != null && !isNaN(rawHeading) ? rawHeading : null;
      return this.out(acc);
    }
    const dt = Math.max((ts - this.t) / 1000, 0.05);
    const raw = hav({ lat: this.lat, lng: this.lng }, { lat, lng });
    // قفزة مستحيلة (أسرع من maxSpeed م/ث) بدقة ضعيفة → نرفضها
    if (raw / dt > this.maxSpeed && acc > 20 && this.rejected < 3) { this.rejected++; return null; }
    this.rejected = 0;
    this.var += dt * this.q * this.q;
    const k = this.var / (this.var + acc * acc);
    const nLat = this.lat + k * (lat - this.lat);
    const nLng = this.lng + k * (lng - this.lng);
    this.var = (1 - k) * this.var;
    const moved = hav({ lat: this.lat, lng: this.lng }, { lat: nLat, lng: nLng });
    const sp = rawSpeed != null && !isNaN(rawSpeed) ? rawSpeed : moved / dt;
    this.speed = this.speed * 0.6 + sp * 0.4;
    if (moved > 2.5 && this.speed > 1.2) {
      const b = bearing({ lat: this.lat, lng: this.lng }, { lat: nLat, lng: nLng });
      this.heading = this.heading == null ? b : lerpAngle(this.heading, b, 0.45);
    } else if (rawHeading != null && !isNaN(rawHeading) && this.speed > 1.2) {
      this.heading = this.heading == null ? rawHeading : lerpAngle(this.heading, rawHeading, 0.3);
    }
    this.lat = nLat; this.lng = nLng; this.t = ts;
    return this.out(Math.sqrt(this.var));
  }
  out(acc) { return { lat: this.lat, lng: this.lng, speed: this.speed, heading: this.heading, acc }; }
}

/* ---------- تنسيق ---------- */
const nf = new Intl.NumberFormat('en-US');
export const num = (n) => nf.format(Math.round(+n || 0));
export const money = (n, cur = 'دج') => { n = +n || 0; return nf.format(Math.abs(n) >= 10 ? Math.round(n) : Math.round(n * 100) / 100) + ' ' + cur; };
export const moneyShort = (n) => {
  n = +n || 0;
  const a = Math.abs(n);
  if (a >= 1e6) return (n / 1e6).toFixed(a >= 1e7 ? 0 : 1).replace(/\.0$/, '') + ' م';
  if (a >= 1e3) return (n / 1e3).toFixed(a >= 1e4 ? 0 : 1).replace(/\.0$/, '') + ' ألف';
  return String(Math.round(n));
};
export const fmtDist = (m) => (m == null || isNaN(m) ? '—' : m < 1000 ? Math.round(m) + ' م' : (m / 1000).toFixed(m < 10000 ? 1 : 0) + ' كم');
export const fmtDur = (s) => {
  if (s == null || isNaN(s)) return '—';
  const m = Math.round(s / 60);
  if (m < 1) return '< 1 د';
  if (m < 60) return m + ' د';
  return Math.floor(m / 60) + ' س ' + (m % 60 ? String(m % 60).padStart(2, '0') + ' د' : '');
};
export const pad = (n) => String(n).padStart(2, '0');
export const dayKey = (ts = Date.now()) => {
  const d = new Date(ts);
  return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate());
};
export const dayStart = (key) => { const [y, m, d] = key.split('-').map(Number); return new Date(y, m - 1, d).getTime(); };
export const addDays = (key, n) => dayKey(dayStart(key) + n * 86400000 + 3600000);
const DAYS = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];
export const dayLabel = (key) => {
  const today = dayKey();
  if (key === today) return 'اليوم';
  if (key === addDays(today, -1)) return 'أمس';
  const d = new Date(dayStart(key));
  return DAYS[d.getDay()] + ' ' + pad(d.getDate()) + '/' + pad(d.getMonth() + 1);
};
export const hhmm = (ts) => { const d = new Date(ts); return pad(d.getHours()) + ':' + pad(d.getMinutes()); };
export const hhmmss = (ts) => { const d = new Date(ts); return pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()); };
export const ago = (ts, now = Date.now()) => {
  if (!ts) return 'لا توجد بيانات';
  const s = Math.max(0, Math.round((now - ts) / 1000));
  if (s < 10) return 'الآن';
  if (s < 60) return 'منذ ' + s + ' ث';
  const m = Math.round(s / 60);
  if (m < 60) return 'منذ ' + m + ' د';
  const h = Math.floor(m / 60);
  if (h < 24) return 'منذ ' + h + ' س' + (m % 60 ? ' ' + (m % 60) + ' د' : '');
  return 'منذ ' + Math.floor(h / 24) + ' يوم';
};

export const toCSV = (rows) =>
  '﻿' +
  rows.map((r) => r.map((c) => { const s = String(c == null ? '' : c); return /[",\r\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; }).join(',')).join('\r\n');

export function download(name, text, type = 'text/csv;charset=utf-8') {
  const blob = new Blob([text], { type });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url; a.download = name;
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 2000);
}

/** استخراج إحداثيات من نص أو رابط خرائط */
export function parseCoords(text) {
  if (!text) return null;
  let t = String(text).trim();
  try { t = decodeURIComponent(t); } catch (e) { /* تجاهل */ }
  const n = '(-?\\d{1,3}(?:\\.\\d+)?)';
  const pats = [new RegExp('!3d' + n + '!4d' + n), new RegExp('@' + n + ',' + n), new RegExp('[?&](?:q|ll|query|destination|center)=' + n + '[,\\s+]+' + n), new RegExp('(-?\\d{1,3}\\.\\d+)\\s*[,;\\s]\\s*(-?\\d{1,3}\\.\\d+)')];
  for (const p of pats) {
    const m = t.match(p);
    if (m && Math.abs(+m[1]) <= 90 && Math.abs(+m[2]) <= 180) return { lat: +m[1], lng: +m[2] };
  }
  return null;
}

/** ترتيب المحطات: الأقرب فالأقرب ثم 2-opt. يعيد معرّفات مرتبة. */
export function orderStops(start, stops) {
  const left = stops.slice();
  const out = [];
  let cur = start;
  while (left.length) {
    let bi = 0, bd = Infinity;
    for (let i = 0; i < left.length; i++) { const d = hav(cur, left[i]); if (d < bd) { bd = d; bi = i; } }
    cur = left.splice(bi, 1)[0];
    out.push(cur);
  }
  let improved = true, guard = 0;
  while (improved && guard++ < 60) {
    improved = false;
    for (let i = 0; i < out.length - 1; i++) {
      for (let j = i + 1; j < out.length; j++) {
        const prev = i === 0 ? start : out[i - 1];
        const a = out[i], b = out[j], next = out[j + 1];
        const before = hav(prev, a) + (next ? hav(b, next) : 0);
        const after = hav(prev, b) + (next ? hav(a, next) : 0);
        if (after < before - 1e-6) { out.splice(i, j - i + 1, ...out.slice(i, j + 1).reverse()); improved = true; }
      }
    }
  }
  return out.map((s) => s.id);
}

export const debounce = (fn, ms) => { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; };

/** مولّد أرقام عشوائية ثابت (للبيانات التجريبية) */
export function rng(seed) {
  let s = seed >>> 0;
  return () => { s = (s + 0x6d2b79f5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
