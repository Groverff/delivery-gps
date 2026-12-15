import * as store from '../js/store.js';
import * as ui from '../js/ui.js';
import { ic } from '../js/icons.js';
import { esc, num, fmtDist, hhmm, dayKey, addDays, dayLabel, ago } from '../js/util.js';
import { state as geo } from '../js/geo.js';
import { communeName, communeColor, workerStatus, workerIndex } from '../js/common.js';
import { workerLinkCard, onWorkerLinkClick } from './cloudui.js';

const { m } = ui;

export function openWorkers() {
  ui.openPage({
    key: 'workers', title: 'العمال', sub: 'تتبّع وإدارة فريق التوزيع', live: 5000,
    actions: `<button class="ib" data-add aria-label="إضافة عامل">${ic('userplus')}</button>`,
    render() {
      const S = store.get();
      const day = dayKey();
      if (!S.workers.length) return ui.empty('لا يوجد عمال بعد. أضف أول عامل وقسّم له المناطق والمواد.', 'users', '<button class="btn primary" data-add>إضافة عامل</button>');
      const tot = store.totals(store.salesFor({ from: day, to: day }));
      return `<div class="kpis">${ui.kpi('مبيعات اليوم', m(tot.total))}${ui.kpi('الفريق النشط', '<bdi dir="ltr">' + S.workers.filter((w) => ['live', 'moving'].includes(workerStatus(w).kind)).length + ' / ' + S.workers.length + '</bdi>')}</div>` +
        S.workers.map((w) => {
          const st = workerStatus(w); const d = store.workerDay(w.id, day);
          const pct = w.target ? Math.min(100, (d.total / w.target) * 100) : 0;
          return `<article class="card wcard" data-w="${w.id}">
            <div class="wc-top">${ui.avatar(w, 'lg')}<div class="wc-id"><h3>${esc(w.name)}</h3><p><i class="st st-${st.kind}"></i>${st.label}${st.kmh ? ' · ' + st.kmh + ' كم/س' : ''} · ${st.age}</p></div><button class="ib sm" data-chase="${w.id}" aria-label="تتبع مباشر">${ic('nav')}</button></div>
            <div class="wc-stats"><div><small>المبيعات</small><b>${m(d.total)}</b></div><div><small>العملاء</small><b>${d.shops}</b></div><div><small>المسافة</small><b>${d.km.toFixed(1)} كم</b></div></div>
            ${w.target ? `<div class="prog"><i style="width:${pct}%"></i></div><p class="mut">${Math.round(pct)}% من هدف اليوم (${m(w.target)})</p>` : ''}
            <div class="wc-z">${w.communes.slice(0, 8).map((c) => `<span class="zc"><i class="dt" style="background:${communeColor(c)}"></i>${esc(communeName(c))}</span>`).join('')}${w.communes.length > 8 ? `<span class="zc">+${w.communes.length - 8}</span>` : ''}${!w.communes.length ? '<span class="mut">لم تُحدَّد مناطق</span>' : ''}</div>
          </article>`;
        }).join('');
    },
    bind(root, ctl) {
      root.addEventListener('click', (e) => {
        if (e.target.closest('[data-add]')) return workerForm();
        const c = e.target.closest('[data-chase]'); if (c) { e.stopPropagation(); return ui.go('chase', c.dataset.chase); }
        const w = e.target.closest('[data-w]'); if (w) openWorker(w.dataset.w);
      });
    },
  });
}

export function openWorker(id) {
  let day = dayKey();
  ui.openPage({
    key: 'worker:' + id, title: (store.worker(id) || {}).name || 'عامل', sub: 'ملف العامل', live: 6000,
    actions: `<button class="ib" data-edit aria-label="تعديل">${ic('edit')}</button>`,
    render(ctl) {
      const w = store.worker(id); if (!w) return ui.empty('العامل غير موجود', 'users');
      ctl.setTitle(w.name, workerStatus(w).label + ' · ' + workerStatus(w).age);
      const st = workerStatus(w); const d = store.workerDay(id, day);
      const sales = store.salesFor({ from: day, to: day, workerId: id });
      const tasks = store.tasksOf(day, id);
      const van = store.vanOf(id);
      const l = store.liveOf(id);
      return `<div class="daynav"><button class="ib sm" data-d="-1">${ic('right')}</button><b>${dayLabel(day)}</b><button class="ib sm" data-d="1" ${day >= dayKey() ? 'disabled' : ''}>${ic('left')}</button></div>
      <div class="kpis k4">${ui.kpi('المبيعات', m(d.total))}${ui.kpi('المحصّل', m(d.cash))}${ui.kpi('العملاء', d.shops)}${ui.kpi('المسافة', d.km.toFixed(1) + ' كم')}</div>
      <div class="actions">
        <button class="btn primary" data-chase>${ic('nav')}تتبع مباشر</button>
        <button class="btn ghost" data-replay>${ic('history')}إعادة المسار</button>
        <button class="btn ghost" data-map ${l ? '' : 'disabled'}>${ic('pin')}على الخريطة</button>
        ${w.phone ? `<a class="btn ghost" href="tel:${esc(w.phone)}">${ic('phone')}اتصال</a>` : ''}
      </div>
      <section class="card"><h4>الحالة</h4><div class="kv"><span>آخر تحديث</span><b>${l ? hhmm(l.ts) + ' — ' + ago(l.ts) : '—'}</b></div><div class="kv"><span>السرعة</span><b>${l ? Math.round((l.speed || 0) * 3.6) + ' كم/س' : '—'}</b></div><div class="kv"><span>موجود الآن في</span><b>${l ? esc(communeNameAt(l)) : '—'}</b></div><div class="kv"><span>أول/آخر نقطة اليوم</span><b>${d.first ? hhmm(d.first) + ' ← ' + hhmm(d.last) : '—'}</b></div>${w.vehicle ? `<div class="kv"><span>المركبة</span><b>${esc(w.vehicle)}</b></div>` : ''}</section>
      ${workerLinkCard(id)}
      <section class="card"><div class="h-row"><h4>المناطق المسندة</h4><button class="lnk" data-edit>تعديل</button></div><div class="wc-z">${w.communes.map((c) => `<span class="zc"><i class="dt" style="background:${communeColor(c)}"></i>${esc(communeName(c))}</span>`).join('') || '<span class="mut">لا مناطق</span>'}</div></section>
      <section class="card"><div class="h-row"><h4>خطة اليوم</h4><button class="lnk" data-plan>فتح الخطة</button></div>${tasks.length ? tasks.map((t, i) => { const s = store.shop(t.shopId); return `<div class="row"><span class="num">${i + 1}</span><div class="r-b"><b>${esc(s ? s.name : '؟')}</b><small>${s ? esc(communeName(s.commune)) : ''}</small></div>${ui.badge(t.status === 'done' ? 'تمت' : t.status === 'skipped' ? 'تخطّي' : 'قادمة', t.status === 'done' ? 'ok' : t.status === 'skipped' ? 'mut' : 'pur')}</div>`; }).join('') : '<p class="mut">لا توجد خطة لهذا اليوم</p>'}</section>
      <section class="card"><div class="h-row"><h4>مخزون السيارة</h4><button class="lnk" data-load>تحميل / إرجاع</button></div>${Object.keys(van).length ? Object.keys(van).map((pid) => { const p = store.product(pid); return `<div class="row"><div class="r-b"><b>${esc(p ? p.name : '؟')}</b></div><b class="qty">${num(van[pid])}</b></div>`; }).join('') : '<p class="mut">السيارة فارغة</p>'}</section>
      <section class="card"><h4>مبيعات اليوم (${sales.length})</h4>${sales.length ? sales.map((t) => { const s = store.shop(t.shopId); return `<div class="row" data-sale="${t.id}"><div class="r-b"><b>${esc(s ? s.name : '؟')}</b><small>${hhmm(t.ts)} · ${t.lines.length} أصناف${t.paid < t.total ? ' · باقي ' + m(t.total - t.paid) : ''}</small></div><b>${m(t.total)}</b></div>`; }).join('') : '<p class="mut">لا مبيعات</p>'}</section>`;
    },
    bind(root, ctl) {
      root.addEventListener('click', async (e) => {
        if (await onWorkerLinkClick(e, id, ctl)) return;
        const dn = e.target.closest('[data-d]'); if (dn) { const n = day === dayKey() && +dn.dataset.d > 0 ? 0 : +dn.dataset.d; day = addDays(day, n); ctl.refresh(); return; }
        if (e.target.closest('[data-edit]')) return workerForm(id);
        if (e.target.closest('[data-chase]')) return ui.go('chase', id);
        if (e.target.closest('[data-replay]')) return ui.go('replay', { wid: id, day });
        if (e.target.closest('[data-map]')) return ui.go('focus', id);
        if (e.target.closest('[data-plan]')) return ui.go('plan', { wid: id });
        if (e.target.closest('[data-load]')) return ui.go('inventory', { loadFor: id });
        const s = e.target.closest('[data-sale]'); if (s) ui.go('sale', s.dataset.sale);
      });
    },
  });
}
import { communeAt } from '../js/geo.js';
const communeNameAt = (l) => { const c = communeAt(l.lng, l.lat); return c ? c.ar : 'خارج الولاية'; };

export function workerForm(id) {
  const S = store.get();
  const w = id ? store.worker(id) : { name: 'العامل ' + (S.workers.length + 1), phone: '', vehicle: '', color: store.WORKER_COLORS[S.workers.length % store.WORKER_COLORS.length], target: 0, communes: [], products: [], active: true };
  const taken = {};
  for (const x of S.workers) if (x.id !== id) for (const c of x.communes) taken[c] = x;
  const zones = geo.list.length
    ? geo.list.map((c) => `<label class="chk ${w.communes.includes(c.id) ? 'on' : ''}"><input type="checkbox" name="communes" value="${c.id}" ${w.communes.includes(c.id) ? 'checked' : ''}><i class="dt" style="background:${communeColor(c.id)}"></i>${esc(c.ar)}${taken[c.id] ? `<small>${esc(taken[c.id].name)}</small>` : ''}</label>`).join('')
    : '<p class="mut">لم تُحمَّل حدود البلديات بعد (تحتاج إنترنت أول مرة).</p>';
  const prods = S.products.map((p) => `<label class="chk ${w.products.includes(p.id) ? 'on' : ''}"><input type="checkbox" name="products" value="${p.id}" ${w.products.includes(p.id) ? 'checked' : ''}>${esc(p.name)}</label>`).join('') || '<p class="mut">أضف منتجات أولًا</p>';
  ui.sheet({
    title: id ? 'تعديل العامل' : 'عامل جديد', tall: true,
    body: `<form class="form" id="wf">
      ${ui.field('الاسم', ui.input('name', w.name, 'required'))}
      <div class="two">${ui.field('الهاتف', ui.input('phone', w.phone, 'inputmode="tel" dir="ltr"'))}${ui.field('المركبة', ui.input('vehicle', w.vehicle))}</div>
      <div class="two">${ui.field('هدف المبيعات اليومي', ui.input('target', w.target || '', 'type="number" min="0" inputmode="numeric"'))}${ui.field('اللون', `<input type="color" name="color" value="${w.color}">`)}</div>
      <div class="fld"><span>المناطق (البلديات) المسندة</span><div class="chks">${zones}</div><em>اللمس يختار البلدية. إن أُسندت لعامل آخر تظهر باسمه (يمكن أن يشترك عاملان في بلدية).</em></div>
      <div class="fld"><span>المواد المسموح ببيعها</span><div class="chks">${prods}</div><em>اتركها فارغة = كل المواد.</em></div>
      <label class="chk wide ${w.active ? 'on' : ''}"><input type="checkbox" name="active" ${w.active ? 'checked' : ''}>العامل نشط</label>
    </form>`,
    actions: `${id ? '<button class="btn danger ghost" data-del>حذف</button>' : ''}<button class="btn ghost" data-close>إلغاء</button><button class="btn primary" data-save>حفظ</button>`,
    onMount(el, ctl) {
      el.addEventListener('change', (e) => { const c = e.target.closest('.chk'); if (c && e.target.type === 'checkbox') c.classList.toggle('on', e.target.checked); });
      el.querySelector('[data-save]').addEventListener('click', () => {
        const f = el.querySelector('#wf');
        if (!f.reportValidity()) return;
        const fd = new FormData(f);
        const data = { name: fd.get('name').trim(), phone: fd.get('phone').trim(), vehicle: fd.get('vehicle').trim(), target: +fd.get('target') || 0, color: fd.get('color'), communes: fd.getAll('communes'), products: fd.getAll('products'), active: fd.get('active') === 'on' };
        if (id) store.updateWorker(id, data); else store.addWorker(data);
        ctl.close(); ui.toast('تم الحفظ', 'ok');
      });
      const del = el.querySelector('[data-del]');
      if (del) del.addEventListener('click', async () => { if (await ui.confirmBox('حذف العامل ومساراته؟ (المبيعات المسجّلة تبقى في السجل)', { danger: true, ok: 'حذف' })) { store.delWorker(id); ctl.close(); ui.toast('تم الحذف'); } });
    },
  });
}
export { workerIndex, fmtDist };
