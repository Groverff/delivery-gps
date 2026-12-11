import * as store from '../js/store.js';
import * as ui from '../js/ui.js';
import { ic } from '../js/icons.js';
import { esc, num, dayKey, dayStart, addDays, toCSV, download, sum, moneyShort } from '../js/util.js';
import { communeName, communeColor } from '../js/common.js';

const { m } = ui;

function daysBetween(a, b) { const out = []; for (let d = a; d <= b; d = addDays(d, 1)) { out.push(d); if (out.length > 120) break; } return out; }

export function openReports() {
  const r = ui.newRange('7');
  ui.openPage({
    key: 'reports', title: 'التقارير', sub: 'أداء العمال والمناطق والمنتجات',
    actions: `<button class="ib" data-csv aria-label="تصدير">${ic('download')}</button>`,
    render() {
      const S = store.get();
      const sales = store.salesFor({ from: r.from, to: r.to });
      const pays = store.paymentsFor({ from: r.from, to: r.to });
      const t = store.totals(sales, pays);
      const days = daysBetween(r.from, r.to);
      const byDay = days.map((d) => ({ d, v: sum(sales.filter((s) => dayKey(s.ts) === d), (s) => s.total) }));
      const maxD = Math.max(1, ...byDay.map((x) => x.v));
      const wk = S.workers.map((w) => { const ss = sales.filter((s) => s.workerId === w.id); const tt = store.totals(ss); let km = 0; for (const d of days) km += store.trackDistance(store.trackOf(w.id, d)) / 1000; return { w, ...tt, km }; }).sort((a, b) => b.total - a.total);
      const owner = sales.filter((s) => !s.workerId || !store.worker(s.workerId));
      const cm = {}; for (const s of sales) { (cm[s.commune || ''] = cm[s.commune || ''] || []).push(s); }
      const cl = Object.entries(cm).map(([id, ss]) => ({ id, ...store.totals(ss) })).sort((a, b) => b.total - a.total);
      const pm = {};
      for (const s of sales) for (const l of s.lines) { const o = (pm[l.pid] = pm[l.pid] || { pid: l.pid, qty: 0, rev: 0, list: 0, cost: 0 }); o.qty += l.qty; o.rev += l.qty * l.price; o.list += l.qty * l.list; o.cost += l.qty * l.cost; }
      const pl = Object.values(pm).sort((a, b) => b.rev - a.rev);
      return `${ui.rangeBar(r)}
      <div class="kpis k4">${ui.kpi('المبيعات', m(t.total))}${ui.kpi('الربح التقديري', m(t.profit), '', 'ok')}${ui.kpi('المحصّل نقدًا', m(t.cash))}${ui.kpi('آجل جديد', m(t.debt), '', t.debt > 0 ? 'warn' : '')}</div>
      <div class="kpis k4">${ui.kpi('العمليات', num(t.count))}${ui.kpi('الوحدات', num(t.units))}${ui.kpi('العملاء', t.shops)}${ui.kpi('متوسط الفاتورة', m(t.count ? t.total / t.count : 0))}</div>
      ${days.length > 1 ? `<section class="card"><h4>المبيعات اليومية</h4><div class="vbars">${byDay.map((x) => `<div class="vb"><i style="height:${Math.max(3, (x.v / maxD) * 100)}%" title="${m(x.v)}"></i><small>${x.d.slice(8)}</small></div>`).join('')}</div><p class="mut">الأعلى: ${m(maxD)}</p></section>` : ''}
      <section class="card"><h4>ترتيب العمال</h4>${wk.length ? ui.bars(wk.map((x) => ({ label: x.w.name, value: x.total, color: x.w.color, dot: x.w.color, sub: `${x.count} عملية · ${x.shops} عميل · ${x.km.toFixed(0)} كم` })), { fmt: (v) => moneyShort(v) }) : '<p class="mut">لا عمال</p>'}${owner.length ? `<p class="mut">+ ${owner.length} عملية مسجّلة من المالك: ${m(sum(owner, (s) => s.total))}</p>` : ''}</section>
      <section class="card"><h4>حسب البلدية</h4>${cl.length ? ui.bars(cl.slice(0, 15).map((x) => ({ label: communeName(x.id), value: x.total, color: communeColor(x.id), dot: communeColor(x.id), sub: x.shops + ' عميل' })), { fmt: (v) => moneyShort(v) }) : '<p class="mut">لا بيانات</p>'}</section>
      <section class="card"><h4>حسب المنتج</h4>${pl.length ? pl.map((x) => { const p = store.product(x.pid); const vr = x.rev - x.list; return `<div class="row"><div class="r-b"><b>${esc(p ? p.name : '؟')}</b><small>${num(x.qty)} وحدة · متوسط البيع ${m(x.qty ? x.rev / x.qty : 0)}${vr ? ` · <span class="${vr < 0 ? 'neg' : 'pos'}">${vr > 0 ? '+' : ''}${m(vr)} عن القائمة</span>` : ''}</small></div><b>${m(x.rev)}</b></div>`; }).join('') : '<p class="mut">لا بيانات</p>'}</section>
      <section class="card"><h4>الالتزام بالأسعار</h4>${wk.length ? wk.map((x) => `<div class="row"><div class="r-b"><b>${esc(x.w.name)}</b><small>إجمالي الفرق عن قائمة الأسعار</small></div><b class="${x.variance < 0 ? 'neg' : x.variance > 0 ? 'pos' : ''}">${x.variance > 0 ? '+' : ''}${m(x.variance)}</b></div>`).join('') : '<p class="mut">—</p>'}</section>`;
    },
    bind(root, ctl) {
      ui.bindRange(root, r, () => ctl.refresh());
      root.addEventListener('click', (e) => {
        if (!e.target.closest('[data-csv]')) return;
        const S = store.get(); const sales = store.salesFor({ from: r.from, to: r.to });
        const rows = [['العامل', 'عدد العمليات', 'العملاء', 'الوحدات', 'المبيعات', 'الربح التقديري', 'الفرق عن القائمة']];
        for (const w of S.workers) { const t = store.totals(sales.filter((s) => s.workerId === w.id)); rows.push([w.name, t.count, t.shops, t.units, t.total, t.profit, t.variance]); }
        rows.push([]); rows.push(['البلدية', 'عدد العمليات', 'العملاء', 'الوحدات', 'المبيعات']);
        const cm = {}; for (const s of sales) (cm[s.commune || ''] = cm[s.commune || ''] || []).push(s);
        for (const [id, ss] of Object.entries(cm)) { const t = store.totals(ss); rows.push([communeName(id), t.count, t.shops, t.units, t.total]); }
        download('report-' + r.from + '_' + r.to + '.csv', toCSV(rows)); ui.toast('تم التصدير', 'ok');
      });
    },
  });
}
export { dayStart };
