/* حدود بلديات ولاية البليدة (25 بلدية) — تُحمَّل في متصفح المستخدم وتُخزَّن محليًا.
   المصدر: حدود OpenStreetMap عبر حزمة geoalgeria (رخصة ODbL — © مساهمو OpenStreetMap). */
import { simplify, pointInPolygon, geomBBox, geomCentroid } from './util.js';

/** جدول الأسماء المعتمد للبلديات الـ25 (للتحقق ولتعويض الأسماء العربية الناقصة) */
export const COMMUNE_TABLE = [
  ['Blida', 'البليدة'], ['Chebli', 'الشبلي'], ['Bouinan', 'بوعينان'], ['Oued El Alleug', 'وادي العلايق'], ['Ouled Yaich', 'أولاد يعيش'],
  ['Chrea', 'الشريعة'], ['El-Affroun', 'العفرون'], ['Chiffa', 'الشفة'], ['Hammam Elouane', 'حمام ملوان'], ['Benkhelil', 'بن خليل'],
  ['Soumaa', 'الصومعة'], ['Mouzaia', 'موزاية'], ['Souhane', 'صوحان'], ['Meftah', 'مفتاح'], ['Ouled Slama', 'أولاد سلامة'],
  ['Boufarik', 'بوفاريك'], ['Larbaa', 'الأربعاء'], ['Oued Djer', 'وادي جر'], ['Beni-Tamou', 'بني تامو'], ['Bouarfa', 'بوعرفة'],
  ['Beni Mered', 'بني مراد'], ['Bougara', 'بوقرة'], ['Guerrouaou', 'قرواو'], ['Ain Romana', 'عين الرمانة'], ['Djebabra', 'جبابرة'],
];

const SOURCES = [
  './data/blida-communes.json',
  'https://cdn.jsdelivr.net/npm/geoalgeria@2.7.0/data/geojson/commune-boundaries/9.geojson',
  'https://unpkg.com/geoalgeria@2.7.0/data/geojson/commune-boundaries/9.geojson',
];
const CACHE_KEY = 'dist.bounds.v1';

export const norm = (s) => String(s || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/[^a-z؀-ۿ0-9]/g, '');
const TABLE_BY_NORM = new Map(COMMUNE_TABLE.map(([fr, ar], i) => [norm(fr), { fr, ar, i }]));

/** لون مميز لكل بلدية: زاوية ذهبية على دائرة الألوان ليبتعد الجيران بصريًا */
export const defaultColor = (i) => `hsl(${Math.round((i * 137.508 + 262) % 360)} 72% 62%)`;

export const state = { list: [], byId: new Map(), status: 'idle', source: '', error: '' };

function build(fc) {
  const out = [];
  for (const f of fc.features || []) {
    if (!f || !f.geometry) continue;
    const p = f.properties || {};
    const w = p.wilaya_code != null ? String(p.wilaya_code).replace(/^0+/, '') : '9';
    if (w !== '9') continue;
    const frName = p.name_fr || p.name || '';
    const t = TABLE_BY_NORM.get(norm(frName));
    const geom = f.geometry.type === 'Polygon' || f.geometry.type === 'MultiPolygon' ? f.geometry : null;
    if (!geom) continue;
    const id = String(p.code_commune || 'c' + norm(frName));
    out.push({ id, fr: t ? t.fr : frName, ar: p.name_ar || (t && t.ar) || frName, daira: p.daira || '', geometry: geom, order: t ? t.i : 99 });
  }
  out.sort((a, b) => a.order - b.order || a.fr.localeCompare(b.fr));
  out.forEach((c, i) => { c.idx = i; c.bbox = geomBBox(c.geometry); c.centroid = geomCentroid(c.geometry) || { lng: (c.bbox[0] + c.bbox[2]) / 2, lat: (c.bbox[1] + c.bbox[3]) / 2 }; c.color = defaultColor(i); });
  return out;
}

function simplifyFC(fc, tol = 0.0002) {
  const sp = (rings) => rings.map((r) => { const s = simplify(r, tol); return s.length >= 4 ? s : r; });
  return {
    type: 'FeatureCollection',
    features: (fc.features || []).map((f) => {
      const g = f.geometry;
      if (!g) return f;
      const geometry = g.type === 'Polygon' ? { type: 'Polygon', coordinates: sp(g.coordinates) } : g.type === 'MultiPolygon' ? { type: 'MultiPolygon', coordinates: g.coordinates.map(sp) } : g;
      // نحتفظ بالخصائص اللازمة فقط لتصغير الحجم
      const p = f.properties || {};
      return { type: 'Feature', properties: { name_fr: p.name_fr, name_ar: p.name_ar, wilaya_code: p.wilaya_code, code_commune: p.code_commune, daira: p.daira }, geometry };
    }),
  };
}

function apply(fc, source) {
  const list = build(fc);
  state.list = list;
  state.byId = new Map(list.map((c) => [c.id, c]));
  state.source = source;
  state.status = list.length ? 'ready' : 'empty';
  return list;
}

async function fetchJson(url, ms = 20000) {
  const ctl = new AbortController();
  const t = setTimeout(() => ctl.abort(), ms);
  try {
    const r = await fetch(url, { signal: ctl.signal });
    if (!r.ok) throw new Error('HTTP ' + r.status);
    return await r.json();
  } finally { clearTimeout(t); }
}

/** يحمّل الحدود: ذاكرة المتصفح ← ملف التطبيق ← الشبكة. لا يختلق أي حدود عند الفشل. */
export async function loadBoundaries({ force = false } = {}) {
  state.status = 'loading';
  if (!force) {
    try {
      const raw = localStorage.getItem(CACHE_KEY);
      if (raw) {
        const fc = JSON.parse(raw);
        if (apply(fc, 'cache').length >= 20) return state;
      }
    } catch (e) { /* نتابع للمصدر التالي */ }
  }
  let lastErr = '';
  for (const url of SOURCES) {
    try {
      const fc = await fetchJson(url);
      if (!fc || !Array.isArray(fc.features)) throw new Error('بنية غير متوقعة');
      const small = simplifyFC(fc);
      const list = apply(small, url.startsWith('http') ? 'network' : 'app');
      if (list.length < 20) throw new Error('عدد البلديات ' + list.length + ' (المتوقع 25)');
      try { localStorage.setItem(CACHE_KEY, JSON.stringify(small)); } catch (e) { /* المساحة ممتلئة: لا مشكلة */ }
      return state;
    } catch (e) { lastErr = String(e && e.message ? e.message : e); }
  }
  state.status = 'error';
  state.error = lastErr;
  state.list = [];
  state.byId = new Map();
  return state;
}

export function clearBoundariesCache() { try { localStorage.removeItem(CACHE_KEY); } catch (e) { /* */ } }

/** البلدية التي تحتوي النقطة (أو null) */
export function communeAt(lng, lat) {
  for (const c of state.list) {
    const b = c.bbox;
    if (lng < b[0] || lng > b[2] || lat < b[1] || lat > b[3]) continue;
    if (pointInPolygon(lng, lat, c.geometry)) return c;
  }
  return null;
}

/** نقطة عشوائية داخل بلدية (للبيانات التجريبية) */
export function randomPointIn(c, rnd) {
  const b = c.bbox;
  for (let i = 0; i < 400; i++) {
    const lng = b[0] + (b[2] - b[0]) * rnd();
    const lat = b[1] + (b[3] - b[1]) * rnd();
    if (pointInPolygon(lng, lat, c.geometry)) return { lat, lng };
  }
  return { lat: c.centroid.lat, lng: c.centroid.lng };
}

/** GeoJSON جاهز للعرض، مع ألوان وإحصاءات اختيارية */
export function toFeatureCollection(colors = {}, extra = {}) {
  return {
    type: 'FeatureCollection',
    features: state.list.map((c) => ({
      type: 'Feature',
      id: c.idx,
      properties: { id: c.id, name: c.ar, fr: c.fr, color: colors[c.id] || c.color, h: extra[c.id] || 0 },
      geometry: c.geometry,
    })),
  };
}
export function labelPoints(colors = {}) {
  return {
    type: 'FeatureCollection',
    features: state.list.map((c) => ({ type: 'Feature', properties: { id: c.id, name: c.ar, color: colors[c.id] || c.color }, geometry: { type: 'Point', coordinates: [c.centroid.lng, c.centroid.lat] } })),
  };
}
export function wilayaBounds() {
  if (!state.list.length) return null;
  let w = 180, s = 90, e = -180, n = -90;
  for (const c of state.list) { w = Math.min(w, c.bbox[0]); s = Math.min(s, c.bbox[1]); e = Math.max(e, c.bbox[2]); n = Math.max(n, c.bbox[3]); }
  return [[w, s], [e, n]];
}
