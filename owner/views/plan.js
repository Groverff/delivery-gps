import * as store from '../js/store.js';
import * as ui from '../js/ui.js';
import { ic } from '../js/icons.js';
import { esc, dayKey, addDays, hav, fmtDist, orderStops } from '../js/util.js';
import { communeName, communeColor } from '../js/common.js';

export function openPlan(arg = {}) {
  const S0 = store.get();
  let wid = arg.wid || (S0.workers[0] && S0.workers[0].id) || '';
  let dayMode = 'today';
  const day = () => (dayMode === 'today' ? dayKey() : addDays(dayKey(), 1));
  ui.openPage({
    key: 'plan', title: 'خطة اليوم', sub: 'ترتيب زيارات كل عامل',
    render() {
      const S = store.get();
      if (!S.workers.length) return ui.empty('أضف عمالًا أولًا', 'users');
      const w = store.worker(wid) || S.workers[0]; wid = w.id;
      const tasks = store.tasksOf(day(), wid);
      const l = store.liveOf(wid); const depot = S.settings.depot;
      let prev = l || depot, dist = 0;
      for (const t of tasks) { const s = store.shop(t.shopId); if (s && prev) { dist += hav(prev, s) * 1.3; prev = s; } }
      const done = tasks.filter((t) => t.status === 'done').length;
      return `<div class="chips-row">${S.workers.map((x) => `<button class="chp ${x.id === wid ? 'on' : ''}" data-wid="${x.id}" style="--c:${x.color}">${ui.avatar(x, 'xs')}${esc(x.name)}</button>`).join('')}</div>
      ${ui.seg('day', [['today', 'اليوم'], ['tomorrow', 'غدًا']], dayMode)}
      <div class="kpis k3">${ui.kpi('المحطات', tasks.length)}${ui.kpi('المنجزة', '<bdi dir="ltr">' + done + ' / ' + tasks.length + '</bdi>')}${ui.kpi('المسافة التقريبية', fmtDist(dist))}</div>
      <div class="actions"><button class="btn primary" data-add>${ic('plus')}إضافة محطات</button><button class="btn ghost" data-auto ${tasks.length < 2 ? 'disabled' : ''}>${ic('route')}ترتيب تلقائي</button>${dayMode === 'today' ? `<button class="btn ghost" data-chase>${ic('nav')}تتبع</button>` : ''}</div>
      ${tasks.map((t, i) => { const s = store.shop(t.shopId); return `<article class="row task ${t.status}" data-t="${t.id}"><span class="num" style="--c:${s ? communeColor(s.commune) : '#777'}">${i + 1}</span><div class="r-b"><b>${esc(s ? s.name : 'عميل محذوف')}</b><small>${s ? esc(communeName(s.commune)) : ''}</small></div>
        <div class="tk-a"><button class="ib sm" data-up="${t.id}" ${i === 0 ? 'disabled' : ''} aria-label="أعلى">${ic('up')}</button><button class="ib sm" data-dn="${t.id}" ${i === tasks.length - 1 ? 'disabled' : ''} aria-label="أسفل">${ic('down')}</button><button class="ib sm ${t.status === 'done' ? 'on' : ''}" data-ck="${t.id}" aria-label="تمت">${ic('check')}</button><button class="ib sm" data-rm="${t.id}" aria-label="حذف">${ic('trash')}</button></div></article>`; }).join('') || ui.empty('لا توجد محطات لهذا اليوم', 'tasks')}`;
    },
    bind(root, ctl) {
      ui.bindSeg(root, (n, v) => { if (n === 'day') { dayMode = v; ctl.refresh(); } });
      root.addEventListener('click', (e) => {
        const wb = e.target.closest('[data-wid]'); if (wb) { wid = wb.dataset.wid; return ctl.refresh(); }
        const tasks = store.tasksOf(day(), wid).slice();
        const idx = (id) => tasks.findIndex((t) => t.id === id);
        const up = e.target.closest('[data-up]'), dn = e.target.closest('[data-dn]'), ck = e.target.closest('[data-ck]'), rm = e.target.closest('[data-rm]');
        if (up) { const i = idx(up.dataset.up); if (i > 0) { [tasks[i - 1], tasks[i]] = [tasks[i], tasks[i - 1]]; store.setTasks(day(), wid, tasks); } return; }
        if (dn) { const i = idx(dn.dataset.dn); if (i < tasks.length - 1) { [tasks[i + 1], tasks[i]] = [tasks[i], tasks[i + 1]]; store.setTasks(day(), wid, tasks); } return; }
        if (ck) { const t = tasks[idx(ck.dataset.ck)]; store.setTaskStatus(day(), wid, t.id, t.status === 'done' ? 'todo' : 'done'); return; }
        if (rm) { store.setTasks(day(), wid, tasks.filter((t) => t.id !== rm.dataset.rm)); return; }
        if (e.target.closest('[data-add]')) return addStops(wid, day());
        if (e.target.closest('[data-chase]')) return ui.go('chase', wid);
        if (e.target.closest('[data-auto]')) {
          const S = store.get(); const l = store.liveOf(wid) || S.settings.depot;
          const todo = tasks.filter((t) => t.status !== 'done'); const doneT = tasks.filter((t) => t.status === 'done');
          const pts = todo.map((t) => store.shop(t.shopId)).filter(Boolean);
          const order = orderStops(l, pts);
          const byShop = new Map(todo.map((t) => [t.shopId, t]));
          store.setTasks(day(), wid, [...doneT, ...order.map((id) => byShop.get(id)).filter(Boolean)]);
          ui.toast('تم ترتيب المحطات الأقرب فالأقرب', 'ok');
        }
      });
    },
  });
}

function addStops(wid, day) {
  const S = store.get();
  const w = store.worker(wid);
  const have = new Set(store.tasksOf(day, wid).map((t) => t.shopId));
  let q = '', onlyMine = true;
  const body = () => {
    const bal = store.balances();
    const list = S.shops.filter((s) => !have.has(s.id) && (!onlyMine || !w.communes.length || w.communes.includes(s.commune)) && (!q || (s.name + s.address).toLowerCase().includes(q.toLowerCase()))).slice(0, 80);
    return `<div class="search">${ic('search')}<input data-keep="q" placeholder="ابحث" value="${esc(q)}"></div><label class="chk ${onlyMine ? 'on' : ''}"><input type="checkbox" data-mine ${onlyMine ? 'checked' : ''}>مناطق هذا العامل فقط</label>
    ${list.map((s) => `<label class="row pick"><input type="checkbox" data-s="${s.id}"><div class="r-b"><b>${esc(s.name)}</b><small>${esc(communeName(s.commune))}${bal[s.id] > 0 ? ' · دين ' + Math.round(bal[s.id]) : ''}</small></div></label>`).join('') || '<p class="mut">لا عملاء</p>'}`;
  };
  const picked = new Set();
  ui.sheet({
    title: 'إضافة محطات — ' + w.name, tall: true, body: body(),
    actions: '<button class="btn ghost" data-close>إلغاء</button><button class="btn primary" data-ok>إضافة</button>',
    onMount(el, ctl) {
      const redraw = () => { ctl.set(body()); ctl.body.querySelectorAll('[data-s]').forEach((i) => (i.checked = picked.has(i.dataset.s))); const k = ctl.body.querySelector('[data-keep]'); if (k) { k.focus(); k.setSelectionRange(q.length, q.length); } };
      el.addEventListener('input', (e) => { if (e.target.dataset.keep === 'q') { q = e.target.value; redraw(); } });
      el.addEventListener('change', (e) => { if (e.target.dataset.s) { e.target.checked ? picked.add(e.target.dataset.s) : picked.delete(e.target.dataset.s); } if (e.target.hasAttribute('data-mine')) { onlyMine = e.target.checked; redraw(); } });
      el.querySelector('[data-ok]').addEventListener('click', () => { picked.forEach((id) => store.addTask(day, wid, id)); ctl.close(); ui.toast('أُضيفت ' + picked.size + ' محطة', 'ok'); });
    },
  });
}
