/* التوجيه: طلب المسار من OSRM + تحويل الخطوات إلى تعليمات عربية (ملاحة خطوة بخطوة) */
import { hav, cumLengths, snapToLine } from './util.js';

const OSRM = 'https://router.project-osrm.org/route/v1/driving/';
const cache = new Map();

const DIR = {
  left: 'يسارًا', right: 'يمينًا', 'slight left': 'قليلًا إلى اليسار', 'slight right': 'قليلًا إلى اليمين',
  'sharp left': 'بحدّة إلى اليسار', 'sharp right': 'بحدّة إلى اليمين', straight: 'إلى الأمام', uturn: 'للخلف',
};
const SIDE = { left: 'يسار', right: 'يمين', 'slight left': 'يسار', 'slight right': 'يمين', 'sharp left': 'يسار', 'sharp right': 'يمين' };
const COMPASS = ['شمالًا', 'شمال شرق', 'شرقًا', 'جنوب شرق', 'جنوبًا', 'جنوب غرب', 'غربًا', 'شمال غرب'];

/** يبني تعليمة عربية من خطوة OSRM. يعيد { text, short } */
export function instruction(step) {
  const { type, modifier: mod, name, exit } = step;
  const on = name ? ' إلى ' + name : '';
  const dir = DIR[mod] || '';
  let text, short;
  switch (type) {
    case 'depart':
      text = 'انطلق' + (step.bearing != null ? ' ' + COMPASS[Math.round(step.bearing / 45) % 8] : '') + (name ? ' على ' + name : '');
      short = 'انطلق'; break;
    case 'arrive':
      text = 'وصلت إلى وجهتك' + (SIDE[mod] ? ' — على ' + SIDE[mod] + 'ك' : '');
      short = 'الوصول'; break;
    case 'turn':
      if (mod === 'uturn') { text = 'استدر للخلف'; short = 'استدر'; }
      else if (mod === 'straight') { text = 'تابع إلى الأمام' + (name ? ' على ' + name : ''); short = 'تابع'; }
      else { text = 'انعطف ' + dir + on; short = 'انعطف ' + dir; }
      break;
    case 'end of road':
      text = 'في نهاية الطريق انعطف ' + (dir || 'للأمام') + on; short = 'انعطف ' + dir; break;
    case 'fork':
      text = 'عند التفرّع ابقَ ' + (mod && mod.includes('left') ? 'إلى اليسار' : mod && mod.includes('right') ? 'إلى اليمين' : 'في المسار الأوسط') + on;
      short = 'تفرّع'; break;
    case 'merge':
      text = 'ادمج ' + (dir || 'في الطريق') + (name ? ' في ' + name : ''); short = 'ادمج'; break;
    case 'on ramp':
      text = 'اتجه إلى المنحدر ' + dir + on; short = 'منحدر'; break;
    case 'off ramp':
      text = 'اخرج من المخرج ' + dir + on; short = 'مخرج'; break;
    case 'roundabout':
    case 'rotary':
    case 'roundabout turn':
      text = exit ? 'في الدوّار، اخرج من المخرج رقم ' + exit + (name ? ' إلى ' + name : '') : 'ادخل الدوّار' + on;
      short = exit ? 'المخرج ' + exit : 'الدوّار'; break;
    case 'exit roundabout':
    case 'exit rotary':
      text = 'اخرج من الدوّار' + on; short = 'اخرج'; break;
    case 'new name':
    case 'continue':
    default:
      text = 'تابع ' + (mod && mod !== 'straight' ? dir + ' ' : '') + (name ? 'على ' + name : 'إلى الأمام');
      short = 'تابع';
  }
  return { text: text.replace(/\s+/g, ' ').trim(), short: short.replace(/\s+/g, ' ').trim() };
}

/** جملة صوتية: "بعد 300 متر، انعطف يمينًا" */
export function spoken(step, dist) {
  const ins = instruction(step).text;
  if (dist == null || dist < 40) return ins;
  const d = dist >= 1000 ? (dist / 1000).toFixed(1).replace('.0', '') + ' كيلومتر' : Math.round(dist / 10) * 10 + ' متر';
  return 'بعد ' + d + '، ' + ins;
}

function straight(wps) {
  const coords = wps.map((p) => [p.lng, p.lat]);
  const cum = cumLengths(coords);
  const dist = cum[cum.length - 1];
  const last = wps[wps.length - 1];
  return {
    source: 'line', coords, cum, dist, dur: dist / 9,
    steps: [
      { type: 'depart', modifier: '', name: '', dist, dur: dist / 9, loc: [wps[0].lng, wps[0].lat], bearing: null, along: 0, ...instruction({ type: 'depart' }) },
      { type: 'arrive', modifier: '', name: '', dist: 0, dur: 0, loc: [last.lng, last.lat], along: dist, ...instruction({ type: 'arrive' }) },
    ],
  };
}

/** يطلب مسارًا يمر بالنقاط بالترتيب. دائمًا يعيد مسارًا (يسقط إلى خط مستقيم عند الفشل). */
export async function getRoute(wps, { signal, timeout = 9000 } = {}) {
  if (wps.length < 2) return straight([wps[0], wps[0]]);
  const key = wps.map((p) => p.lng.toFixed(4) + ',' + p.lat.toFixed(4)).join(';');
  if (cache.has(key)) return cache.get(key);
  const ctl = new AbortController();
  const to = setTimeout(() => ctl.abort(), timeout);
  if (signal) signal.addEventListener('abort', () => ctl.abort());
  try {
    const url = OSRM + wps.map((p) => p.lng.toFixed(6) + ',' + p.lat.toFixed(6)).join(';') + '?overview=full&geometries=geojson&steps=true';
    const r = await fetch(url, { signal: ctl.signal });
    if (!r.ok) throw new Error('HTTP ' + r.status);
    const j = await r.json();
    if (j.code !== 'Ok' || !j.routes || !j.routes[0]) throw new Error(j.code || 'no route');
    const rt = j.routes[0];
    const coords = rt.geometry.coordinates;
    const cum = cumLengths(coords);
    const steps = [];
    for (const leg of rt.legs) {
      for (const s of leg.steps) {
        const m = s.maneuver;
        const st = { type: m.type, modifier: m.modifier || '', name: s.name || '', exit: m.exit, dist: s.distance, dur: s.duration, loc: m.location, bearing: m.bearing_after };
        Object.assign(st, instruction(st));
        steps.push(st);
      }
    }
    // موضع كل خطوة على الخط (للتتبع وللمسافة حتى المنعطف التالي)
    for (const s of steps) {
      const sn = snapToLine(coords, cum, { lng: s.loc[0], lat: s.loc[1] });
      s.along = sn ? sn.along : 0;
    }
    steps.forEach((s, i) => { if (i > 0 && s.along < steps[i - 1].along) s.along = steps[i - 1].along; });
    const out = { source: 'osrm', coords, cum, dist: cum[cum.length - 1] || rt.distance, dur: rt.duration, steps };
    cache.set(key, out);
    if (cache.size > 60) cache.delete(cache.keys().next().value);
    return out;
  } catch (e) {
    return straight(wps);
  } finally { clearTimeout(to); }
}

export { hav };
