/* دوال مشتركة بين الشاشات */
import * as store from './store.js';
import { state as geo } from './geo.js';
import { ago, hhmm, dayKey } from './util.js';

export const commune = (id) => geo.byId.get(id) || null;
export const communeName = (id) => { const c = geo.byId.get(id); return c ? c.ar : id ? '—' : 'خارج الحدود'; };
export const communeColor = (id) => { const c = geo.byId.get(id); return (store.settings().colors || {})[id] || (c ? c.color : '#7C6BA8'); };
export const colorsMap = () => { const m = {}; for (const c of geo.list) m[c.id] = communeColor(c.id); return m; };

/** حالة العامل بالنسبة لآخر تحديث */
export function workerStatus(w, now = Date.now()) {
  const l = store.liveOf(w.id);
  const st = store.settings();
  if (!w.active) return { kind: 'off', label: 'موقوف', color: '#6B5F8A', age: '' };
  if (!l) return { kind: 'none', label: 'بلا بيانات', color: '#6B5F8A', age: 'لا توجد بيانات' };
  const stale = now - l.ts > st.staleMin * 60000;
  if (stale) return { kind: 'stale', label: 'غير متصل', color: '#F59E0B', age: ago(l.ts, now), ts: l.ts };
  const moving = (l.speed || 0) * 3.6 > 3;
  return { kind: moving ? 'moving' : 'live', label: moving ? 'يتحرك' : l.state === 'visiting' ? 'عند عميل' : 'متوقف', color: '#34D399', age: ago(l.ts, now), ts: l.ts, kmh: Math.round((l.speed || 0) * 3.6) };
}
export const workerIndex = (w) => store.get().workers.findIndex((x) => x.id === w.id) + 1;

/** لون العميل على الخريطة: أخضر=زير اليوم، بنفسجي=مخطط، كهرماني=دين مرتفع، رمادي=عادي */
export function shopColor(s, ctx) {
  if (ctx.visited.has(s.id)) return '#34D399';
  if (ctx.planned.has(s.id)) return '#C084FC';
  if ((ctx.bal[s.id] || 0) > store.settings().debtLimit) return '#F59E0B';
  return '#8e7fc0';
}
export function todayContext() {
  const day = dayKey();
  const visited = new Set(store.salesFor({ from: day, to: day }).map((t) => t.shopId));
  const planned = new Set();
  const t = store.get().tasks[day] || {};
  for (const w in t) for (const k of t[w]) if (k.status !== 'done') planned.add(k.shopId);
  return { day, visited, planned, bal: store.balances() };
}
export { ago, hhmm };

/** أنواع الأماكن التجارية (يطابق kind في قاعدة البيانات وتطبيق العامل) */
export const KINDS = [
  ['shop', 'محل / بقالة'], ['supermarket', 'سوبرماركت'], ['hyper', 'هايبرماركت'], ['mall', 'مول / مركز تجاري'],
  ['wholesale', 'جملة / مخزن'], ['pharmacy', 'صيدلية / براباراما'], ['horeca', 'مطعم / مقهى / فندق'], ['institution', 'مؤسسة / مدرسة / إدارة'], ['other', 'أخرى'],
];
export const kindLabel = (k) => (KINDS.find((x) => x[0] === (k || 'shop')) || KINDS[0])[1];
