/* هيكل الواجهة: صفحات منزلقة، أوراق سفلية، إشعارات، حوارات تأكيد، ومكوّنات صغيرة مشتركة */
import { ic } from './icons.js';
import { esc, money, num, dayKey, addDays, dayLabel, debounce } from './util.js';
import * as store from './store.js';

let pagesEl, sheetsEl, toastsEl;
let ignorePop = 0;
const stack = [];
const registry = {};

export const register = (key, fn) => { registry[key] = fn; };
export const go = (key, arg) => { if (!registry[key]) { toast('هذه الشاشة غير متاحة بعد', 'warn'); return null; } return registry[key](arg); };

export function mount({ pages, sheets, toasts }) {
  pagesEl = pages; sheetsEl = sheets; toastsEl = toasts;
  window.addEventListener('popstate', () => {
    if (ignorePop > 0) { ignorePop--; return; }
    if (sheetStack.length) { sheetStack[sheetStack.length - 1].close(true); return; }
    const want = (history.state && history.state.depth) || 0;
    while (stack.length > want) popTop();
  });
  const rf = debounce(() => { const top = stack[stack.length - 1]; if (top && !top.frozen) top.refresh(); }, 120);
  store.on('change', rf);
}

/* ---------- الصفحات ---------- */
/** render(ctl) → HTML؛ bind(root, ctl) مرة واحدة لتعليق الأحداث؛ actions: HTML لأزرار الرأس */
export function openPage({ key, title, sub = '', render, bind, actions = '', live = 0, onClose, noRefresh = false }) {
  const root = document.createElement('section');
  root.className = 'page';
  root.dataset.page = key;
  const ctl = {
    key, el: root, title, state: {}, frozen: false,
    setTitle(t, s) { root.querySelector('.ph-t').textContent = t; if (s != null) root.querySelector('.ph-s').textContent = s; },
    refresh() {
      const body = root.querySelector('.pb');
      const st = body.scrollTop;
      const ae = document.activeElement;
      const keep = ae && root.contains(ae) && ae.dataset && ae.dataset.keep ? { k: ae.dataset.keep, s: ae.selectionStart, e: ae.selectionEnd } : null;
      body.innerHTML = render(ctl);
      body.scrollTop = st;
      if (keep) { const n = body.querySelector(`[data-keep="${keep.k}"]`); if (n) { n.focus(); try { n.setSelectionRange(keep.s, keep.e); } catch (e) { /* */ } } }
    },
    close() { const i = stack.indexOf(ctl); if (i < 0) return; if (i === stack.length - 1) history.back(); else { removePage(ctl); } },
    onClose,
  };
  root.innerHTML = `<header class="ph"><button class="ib" data-back aria-label="رجوع">${ic('right')}</button><div class="ph-tt"><h2 class="ph-t">${esc(title)}</h2><p class="ph-s">${esc(sub)}</p></div><div class="ph-a">${actions}</div></header><div class="pb"></div>`;
  pagesEl.appendChild(root);
  stack.push(ctl);
  history.pushState({ ui: 1, depth: stack.length }, '');
  root.querySelector('[data-back]').addEventListener('click', () => ctl.close());
  ctl.refresh();
  if (bind) bind(root, ctl);
  if (live) ctl.timer = setInterval(() => { if (stack[stack.length - 1] === ctl && !ctl.frozen && !noRefresh) ctl.refresh(); }, live);
  requestAnimationFrame(() => root.classList.add('in'));
  document.body.classList.add('has-page');
  return ctl;
}
function removePage(ctl) {
  const i = stack.indexOf(ctl); if (i < 0) return;
  stack.splice(i, 1);
  clearInterval(ctl.timer);
  ctl.el.classList.remove('in');
  setTimeout(() => ctl.el.remove(), 260);
  if (ctl.onClose) ctl.onClose();
  if (!stack.length) document.body.classList.remove('has-page');
}
function popTop() { const t = stack[stack.length - 1]; if (t) removePage(t); }
export function closeAll() {
  const n = stack.length;
  if (!n) return;
  stack.slice().reverse().forEach((p) => removePage(p));
  history.go(-n);
}
export const topPage = () => stack[stack.length - 1] || null;
export const pageCount = () => stack.length;
/** يُخفي الصفحات مؤقتًا (لاختيار موقع على الخريطة مثلًا) */
export function hidePages(v) { document.body.classList.toggle('pages-hidden', v); stack.forEach((p) => (p.frozen = v)); }

/* ---------- الأوراق السفلية ---------- */
const sheetStack = [];
export function sheet({ title = '', body = '', actions = '', onMount, onClose, tall = false, cls = '' }) {
  const wrap = document.createElement('div');
  wrap.className = 'sh-wrap';
  wrap.innerHTML = `<div class="sh-bd"></div><div class="sh ${tall ? 'tall' : ''} ${cls}" role="dialog" aria-modal="true"><div class="sh-grab"></div>${title ? `<div class="sh-h"><h3>${esc(title)}</h3><button class="ib sm" data-x aria-label="إغلاق">${ic('close')}</button></div>` : ''}<div class="sh-b">${body}</div>${actions ? `<div class="sh-f">${actions}</div>` : ''}</div>`;
  sheetsEl.appendChild(wrap);
  history.pushState({ ui: 1, sheet: 1, depth: (history.state && history.state.depth) || 0 }, '');
  const ctl = {
    el: wrap, body: wrap.querySelector('.sh-b'),
    set(html) { wrap.querySelector('.sh-b').innerHTML = html; },
    close(fromPop) {
      const i = sheetStack.indexOf(ctl); if (i < 0) return;
      sheetStack.splice(i, 1);
      wrap.classList.remove('in');
      setTimeout(() => wrap.remove(), 230);
      if (!fromPop) { ignorePop++; history.back(); }
      if (onClose) onClose();
    },
  };
  sheetStack.push(ctl);
  wrap.querySelector('.sh-bd').addEventListener('click', () => ctl.close());
  const x = wrap.querySelector('[data-x]'); if (x) x.addEventListener('click', () => ctl.close());
  wrap.addEventListener('click', (e) => { const c = e.target.closest('[data-close]'); if (c) ctl.close(); });
  if (onMount) onMount(wrap, ctl);
  requestAnimationFrame(() => wrap.classList.add('in'));
  return ctl;
}
export const closeSheets = () => sheetStack.slice().forEach((s) => s.close());

export function confirmBox(msg, { ok = 'تأكيد', danger = false, title = 'تأكيد' } = {}) {
  return new Promise((res) => {
    let done = false;
    const s = sheet({ title, body: `<p class="msg">${esc(msg)}</p>`, actions: `<button class="btn ghost" data-close>إلغاء</button><button class="btn ${danger ? 'danger' : 'primary'}" data-ok>${esc(ok)}</button>`, onClose: () => { if (!done) res(false); },
      onMount: (w, c) => w.querySelector('[data-ok]').addEventListener('click', () => { done = true; res(true); c.close(); }) });
    return s;
  });
}

export function toast(msg, kind = '') {
  const t = document.createElement('div');
  t.className = 'toast ' + kind;
  t.textContent = msg;
  toastsEl.appendChild(t);
  requestAnimationFrame(() => t.classList.add('in'));
  setTimeout(() => { t.classList.remove('in'); setTimeout(() => t.remove(), 250); }, 2600);
}

/* ---------- مكوّنات HTML صغيرة ---------- */
export const badge = (t, k = '') => `<span class="bdg ${k}">${esc(t)}</span>`;
export const empty = (msg, icon = 'box', cta = '') => `<div class="empty">${ic(icon)}<p>${esc(msg)}</p>${cta}</div>`;
export const kpi = (label, value, sub = '', cls = '') => `<div class="kpi ${cls}"><small>${esc(label)}</small><b>${value}</b>${sub ? `<em>${sub}</em>` : ''}</div>`;
export const avatar = (w, size = '') => `<span class="av ${size}" style="--c:${w ? w.color : '#7C3AED'}">${w ? esc((w.name.match(/\d+/) || [w.name[0]])[0]) : '؟'}</span>`;
export const dot = (c) => `<i class="dt" style="background:${c}"></i>`;
export const cur = () => store.settings().currency;
export const m = (n) => money(n, cur());

export function seg(name, opts, val) {
  return `<div class="seg" data-seg="${name}">${opts.map(([v, l]) => `<button type="button" class="${String(v) === String(val) ? 'on' : ''}" data-v="${esc(v)}">${esc(l)}</button>`).join('')}</div>`;
}
export function select(name, opts, val, attrs = '') {
  return `<select name="${name}" ${attrs}>${opts.map(([v, l]) => `<option value="${esc(v)}" ${String(v) === String(val) ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select>`;
}
export const field = (label, inner, hint = '') => `<label class="fld"><span>${esc(label)}</span>${inner}${hint ? `<em>${hint}</em>` : ''}</label>`;
export const input = (name, val = '', attrs = '') => `<input name="${name}" value="${esc(val)}" ${attrs}>`;

/** أشرطة أفقية بسيطة: items=[{label,value,color,sub}] */
export function bars(items, { fmt = (v) => num(v), max } = {}) {
  const mx = max || Math.max(1, ...items.map((i) => i.value));
  return `<div class="bars">${items.map((i) => `<div class="br"><div class="br-l">${i.dot ? dot(i.dot) : ''}<span>${esc(i.label)}</span></div><div class="br-t"><i style="width:${Math.max(2, (i.value / mx) * 100)}%;background:${i.color || 'var(--grad)'}"></i></div><b>${fmt(i.value)}</b>${i.sub ? `<em>${i.sub}</em>` : ''}</div>`).join('')}</div>`;
}

/** شريط نطاق التواريخ: يعيد HTML، والحالة في obj {preset, from, to} */
export function rangeBar(r) {
  return `<div class="rng">${seg('preset', [['today', 'اليوم'], ['yest', 'أمس'], ['7', '7 أيام'], ['30', '30 يوم'], ['custom', 'مخصص']], r.preset)}${r.preset === 'custom' ? `<div class="rng-c"><input type="date" data-rng="from" value="${r.from}"><span>←</span><input type="date" data-rng="to" value="${r.to}"></div>` : ''}</div>`;
}
export function applyPreset(r, p) {
  const t = dayKey();
  r.preset = p;
  if (p === 'today') { r.from = r.to = t; } else if (p === 'yest') { r.from = r.to = addDays(t, -1); } else if (p === '7') { r.from = addDays(t, -6); r.to = t; } else if (p === '30') { r.from = addDays(t, -29); r.to = t; }
}
export const newRange = (p = 'today') => { const r = { preset: p, from: '', to: '' }; applyPreset(r, p); return r; };
export function bindRange(root, r, done) {
  root.addEventListener('click', (e) => { const b = e.target.closest('[data-seg=preset] button'); if (b) { applyPreset(r, b.dataset.v); done(); } });
  root.addEventListener('change', (e) => { const i = e.target.closest('[data-rng]'); if (i && i.value) { r[i.dataset.rng] = i.value; done(); } });
}
export const rangeLabel = (r) => (r.from === r.to ? dayLabel(r.from) : dayLabel(r.from) + ' ← ' + dayLabel(r.to));

/** يربط مجموعات seg داخل عنصر: يستدعي cb(name, value) */
export function bindSeg(root, cb) {
  root.addEventListener('click', (e) => { const b = e.target.closest('[data-seg] button'); if (!b) return; const g = b.parentElement; g.querySelectorAll('button').forEach((x) => x.classList.toggle('on', x === b)); cb(g.dataset.seg, b.dataset.v, b); });
}
export const formData = (form) => Object.fromEntries(new FormData(form).entries());
