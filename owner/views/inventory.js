import * as store from '../js/store.js';
import * as ui from '../js/ui.js';
import { ic } from '../js/icons.js';
import { esc, num, hhmm, dayKey, dayLabel } from '../js/util.js';

const MOVE = { load: ['تحميل للسيارة', 'pur'], return: ['إرجاع للمستودع', 'ok'], receive: ['استلام بضاعة', 'ok'], adjust: ['تعديل جرد', 'warn'] };

export function openInventory(arg = {}) {
  let tab = arg.loadFor ? 'vans' : 'wh';
  ui.openPage({
    key: 'inventory', title: 'المخزون', sub: 'المستودع وسيارات العمال',
    render() {
      const S = store.get();
      const tabs = ui.seg('tab', [['wh', 'المستودع'], ['vans', 'السيارات'], ['log', 'الحركات']], tab);
      if (tab === 'wh') {
        return `${tabs}<div class="actions"><button class="btn primary" data-recv>${ic('download')}استلام بضاعة</button></div>
        ${S.products.map((p) => `<article class="row" data-adj="${p.id}"><span class="pin sq ${p.min > 0 && p.stock <= p.min ? 'warn' : ''}">${ic('box')}</span><div class="r-b"><b>${esc(p.name)}</b><small>${p.min > 0 && p.stock <= p.min ? '⚠ أقل من حد التنبيه (' + p.min + ')' : esc(p.unit)}</small></div><b class="qty">${num(p.stock)}</b></article>`).join('') || ui.empty('لا منتجات', 'box')}`;
      }
      if (tab === 'vans') {
        return `${tabs}${S.workers.map((w) => { const van = store.vanOf(w.id); const ids = Object.keys(van); return `<section class="card"><div class="h-row"><div class="wh">${ui.avatar(w, 'sm')}<h4>${esc(w.name)}</h4></div><button class="lnk" data-load="${w.id}">تحميل / إرجاع</button></div>${ids.length ? ids.map((pid) => { const p = store.product(pid); return `<div class="row"><div class="r-b"><b>${esc(p ? p.name : '؟')}</b></div><b class="qty">${num(van[pid])}</b></div>`; }).join('') : '<p class="mut">السيارة فارغة</p>'}</section>`; }).join('') || ui.empty('لا عمال', 'users')}`;
      }
      const moves = S.moves.slice().sort((a, b) => b.ts - a.ts).slice(0, 80);
      return `${tabs}${moves.map((mv) => { const p = store.product(mv.pid); const w = store.worker(mv.workerId); const t = MOVE[mv.type] || [mv.type, '']; return `<div class="row"><div class="r-b"><b>${esc(p ? p.name : '؟')}</b><small>${dayLabel(dayKey(mv.ts))} ${hhmm(mv.ts)}${w ? ' · ' + esc(w.name) : ''}</small></div>${ui.badge(t[0], t[1])}<b class="qty">${mv.qty > 0 ? '+' : ''}${num(mv.qty)}</b></div>`; }).join('') || ui.empty('لا حركات بعد', 'history')}`;
    },
    bind(root, ctl) {
      ui.bindSeg(root, (n, v) => { if (n === 'tab') { tab = v; ctl.refresh(); } });
      root.addEventListener('click', (e) => {
        if (e.target.closest('[data-recv]')) return receiveSheet();
        const l = e.target.closest('[data-load]'); if (l) return loadSheet(l.dataset.load);
        const a = e.target.closest('[data-adj]'); if (a) adjustSheet(a.dataset.adj);
      });
      if (arg.loadFor) setTimeout(() => loadSheet(arg.loadFor), 250);
    },
  });
}

function receiveSheet() {
  const S = store.get();
  ui.sheet({
    title: 'استلام بضاعة في المستودع', tall: true,
    body: `<form class="form" id="rf"><p class="mut">أدخل الكميات المستلمة فقط.</p>${S.products.map((p) => `<div class="pr-o"><span>${esc(p.name)}<small>الحالي ${num(p.stock)}</small></span><input type="number" min="0" step="any" inputmode="decimal" data-q="${p.id}" placeholder="0"></div>`).join('')}</form>`,
    actions: '<button class="btn ghost" data-close>إلغاء</button><button class="btn primary" data-ok>تسجيل الاستلام</button>',
    onMount(el, ctl) { el.querySelector('[data-ok]').addEventListener('click', () => { let n = 0; el.querySelectorAll('[data-q]').forEach((i) => { const q = +i.value; if (q > 0) { store.receiveStock(i.dataset.q, q); n++; } }); ctl.close(); ui.toast(n ? 'تم تسجيل ' + n + ' صنف' : 'لا كميات', n ? 'ok' : 'warn'); }); },
  });
}

function adjustSheet(pid) {
  const p = store.product(pid);
  ui.sheet({
    title: 'جرد: ' + p.name,
    body: `<form class="form">${ui.field('الكمية الفعلية في المستودع', `<input id="aq" type="number" min="0" step="any" inputmode="decimal" value="${p.stock}">`, 'سيُسجَّل الفرق كتعديل جرد')}</form>`,
    actions: '<button class="btn ghost" data-close>إلغاء</button><button class="btn primary" data-ok>حفظ</button>',
    onMount(el, ctl) { el.querySelector('[data-ok]').addEventListener('click', () => { const v = +el.querySelector('#aq').value; if (v >= 0) { store.adjustStock(pid, v, 'جرد'); ctl.close(); ui.toast('تم', 'ok'); } }); },
  });
}

export function loadSheet(wid) {
  const S = store.get();
  let mode = 'load';
  const w = store.worker(wid); if (!w) return;
  const body = () => {
    const van = store.vanOf(wid);
    const list = S.products.filter((p) => mode === 'load' ? true : (van[p.id] || 0) > 0);
    return `${ui.seg('mode', [['load', 'تحميل من المستودع'], ['return', 'إرجاع للمستودع']], mode)}<form class="form" id="lf">${list.map((p) => `<div class="pr-o"><span>${esc(p.name)}<small>${mode === 'load' ? 'المستودع ' + num(p.stock) + ' · السيارة ' + num(van[p.id] || 0) : 'في السيارة ' + num(van[p.id] || 0)}</small></span><input type="number" min="0" step="any" inputmode="decimal" data-q="${p.id}" placeholder="0"></div>`).join('') || '<p class="mut">لا أصناف</p>'}</form>`;
  };
  ui.sheet({
    title: 'سيارة ' + w.name, tall: true, body: body(),
    actions: '<button class="btn ghost" data-close>إلغاء</button><button class="btn primary" data-ok>تنفيذ</button>',
    onMount(el, ctl) {
      ui.bindSeg(el, (n, v) => { if (n === 'mode') { mode = v; ctl.set(body()); } });
      el.querySelector('[data-ok]').addEventListener('click', () => {
        let ok = 0, bad = 0;
        el.querySelectorAll('[data-q]').forEach((i) => { const q = +i.value; if (q > 0) (store.loadVan(wid, i.dataset.q, mode === 'load' ? q : -q) ? ok++ : bad++); });
        if (bad) ui.toast(bad + ' صنف تعذّر (الكمية غير كافية)', 'warn'); else ui.toast(ok ? 'تم' : 'لا كميات', ok ? 'ok' : 'warn');
        if (ok || !bad) ctl.close();
      });
    },
  });
}
