import * as store from '../js/store.js';
import * as ui from '../js/ui.js';
import { ic } from '../js/icons.js';
import { esc, num, hhmm, dayKey, dayLabel, toCSV, download } from '../js/util.js';
import { state as geo } from '../js/geo.js';
import { communeName } from '../js/common.js';

const { m } = ui;

export function openSales(arg = {}) {
  const r = ui.newRange(arg.preset || 'today');
  const f = { workerId: arg.workerId || '', communeId: '', pid: '' };
  ui.openPage({
    key: 'sales', title: 'المبيعات', sub: 'كل عملية بيع بسعرها الفعلي',
    actions: `<button class="ib" data-csv aria-label="تصدير">${ic('download')}</button><button class="ib" data-add aria-label="تسجيل بيع">${ic('plus')}</button>`,
    render() {
      const S = store.get();
      const sales = store.salesFor({ from: r.from, to: r.to, ...f });
      const pays = store.paymentsFor({ from: r.from, to: r.to, workerId: f.workerId });
      const t = store.totals(sales, pays);
      return `${ui.rangeBar(r)}
      <div class="two">${ui.select('w', [['', 'كل العمال'], ...S.workers.map((w) => [w.id, w.name])], f.workerId, 'data-f="workerId"')}${ui.select('c', [['', 'كل البلديات'], ...geo.list.map((c) => [c.id, c.ar])], f.communeId, 'data-f="communeId"')}</div>
      ${ui.select('p', [['', 'كل المنتجات'], ...S.products.map((p) => [p.id, p.name])], f.pid, 'data-f="pid"')}
      <div class="kpis k4">${ui.kpi('المبيعات', m(t.total))}${ui.kpi('المقبوض عند البيع', m(t.paid))}${ui.kpi('آجل', m(t.debt), '', t.debt > 0 ? 'warn' : '')}${ui.kpi('ربح تقديري', m(t.profit), '', 'ok')}</div>
      ${t.variance ? `<p class="note ${t.variance < 0 ? 'warn' : 'ok'}">فرق الأسعار عن القائمة: ${t.variance > 0 ? '+' : ''}${m(t.variance)} ${t.variance < 0 ? '(بيع بأقل من القائمة)' : '(بيع بأعلى من القائمة)'}</p>` : ''}
      <p class="mut cnt">${num(sales.length)} عملية · ${num(t.units)} وحدة · ${t.shops} عميل</p>
      ${sales.slice(0, 150).map((s) => { const sh = store.shop(s.shopId); const w = store.worker(s.workerId); const v = store.saleVariance(s); return `<article class="row" data-sale="${s.id}"><span class="av xs" style="--c:${w ? w.color : '#666'}">${esc(w ? (w.name.match(/\d+/) || [w.name[0]])[0] : '؟')}</span><div class="r-b"><b>${esc(sh ? sh.name : 'عميل محذوف')}</b><small>${dayLabel(dayKey(s.ts))} ${hhmm(s.ts)} · ${esc(communeName(s.commune))} · ${s.lines.length} أصناف${s.paid < s.total ? ' · آجل ' + m(s.total - s.paid) : ''}${v < 0 ? ' · خصم' : ''}</small></div><b>${m(s.total)}</b></article>`; }).join('') || ui.empty('لا مبيعات في هذه الفترة', 'receipt')}`;
    },
    bind(root, ctl) {
      ui.bindRange(root, r, () => ctl.refresh());
      root.addEventListener('change', (e) => { const k = e.target.dataset.f; if (k) { f[k] = e.target.value; ctl.refresh(); } });
      root.addEventListener('click', (e) => {
        if (e.target.closest('[data-add]')) return saleForm({ workerId: f.workerId });
        if (e.target.closest('[data-csv]')) return exportSales(store.salesFor({ from: r.from, to: r.to, ...f }), r);
        const s = e.target.closest('[data-sale]'); if (s) saleSheet(s.dataset.sale);
      });
    },
  });
}

export function exportSales(sales, r) {
  const rows = [['التاريخ', 'الوقت', 'العامل', 'العميل', 'البلدية', 'المنتج', 'الكمية', 'سعر البيع', 'سعر القائمة', 'الإجمالي', 'الفرق عن القائمة', 'خط العرض', 'خط الطول']];
  for (const s of sales.slice().reverse()) {
    const w = store.worker(s.workerId); const sh = store.shop(s.shopId);
    for (const l of s.lines) { const p = store.product(l.pid); rows.push([dayKey(s.ts), hhmm(s.ts), w ? w.name : '', sh ? sh.name : '', communeName(s.commune), p ? p.name : l.pid, l.qty, l.price, l.list, l.qty * l.price, l.qty * (l.price - l.list), s.lat != null ? s.lat.toFixed(5) : '', s.lng != null ? s.lng.toFixed(5) : '']); }
  }
  download('sales-' + r.from + '_' + r.to + '.csv', toCSV(rows));
  ui.toast('تم تصدير ' + (rows.length - 1) + ' سطر', 'ok');
}

export function saleSheet(id) {
  const s = store.get().sales.find((x) => x.id === id); if (!s) return;
  const sh = store.shop(s.shopId); const w = store.worker(s.workerId);
  const v = store.saleVariance(s);
  ui.sheet({
    title: 'تفاصيل البيع', tall: true,
    body: `<div class="kv"><span>العميل</span><b>${esc(sh ? sh.name : '—')}</b></div><div class="kv"><span>العامل</span><b>${esc(w ? w.name : '—')}</b></div><div class="kv"><span>الوقت</span><b>${dayLabel(dayKey(s.ts))} ${hhmm(s.ts)}</b></div><div class="kv"><span>البلدية</span><b>${esc(communeName(s.commune))}</b></div>
    <h4>الأصناف</h4>${s.lines.map((l) => { const p = store.product(l.pid); const d = l.price - l.list; return `<div class="row"><div class="r-b"><b>${esc(p ? p.name : '؟')}</b><small>${num(l.qty)} × ${m(l.price)}${d ? ` <span class="${d < 0 ? 'neg' : 'pos'}">(القائمة ${m(l.list)})</span>` : ''}</small></div><b>${m(l.qty * l.price)}</b></div>`; }).join('')}
    <div class="kv big"><span>الإجمالي</span><b>${m(s.total)}</b></div><div class="kv"><span>المدفوع</span><b>${m(s.paid)}</b></div>${s.paid < s.total ? `<div class="kv"><span>المتبقي</span><b class="neg">${m(s.total - s.paid)}</b></div>` : ''}${v ? `<div class="kv"><span>الفرق عن القائمة</span><b class="${v < 0 ? 'neg' : 'pos'}">${v > 0 ? '+' : ''}${m(v)}</b></div>` : ''}<div class="kv"><span>الربح التقديري</span><b>${m(store.saleProfit(s))}</b></div>
    ${s.lat != null ? `<div class="kv"><span>موقع التسجيل</span><b dir="ltr">${s.lat.toFixed(5)}, ${s.lng.toFixed(5)}</b></div>` : ''}${s.note ? `<div class="kv"><span>ملاحظة</span><b>${esc(s.note)}</b></div>` : ''}`,
    actions: `<button class="btn danger ghost" data-del>حذف البيع</button>${s.lat != null ? '<button class="btn ghost" data-map>على الخريطة</button>' : ''}<button class="btn primary" data-close>إغلاق</button>`,
    onMount(el, ctl) {
      el.querySelector('[data-del]').addEventListener('click', async () => { if (await ui.confirmBox('حذف عملية البيع؟ ستعود الكميات إلى سيارة العامل.', { danger: true, ok: 'حذف' })) { store.delSale(id); ctl.close(); ui.toast('تم الحذف'); } });
      const mp = el.querySelector('[data-map]'); if (mp) mp.addEventListener('click', () => { ctl.close(); ui.go('focusPoint', { lat: s.lat, lng: s.lng }); });
    },
  });
}

export function saleForm({ shopId = '', workerId = '' } = {}) {
  const S = store.get();
  if (!S.shops.length || !S.products.length) return ui.toast('أضف عملاء ومنتجات أولًا', 'warn');
  let shop = shopId || S.shops[0].id;
  const wk = workerId || (S.workers[0] && S.workers[0].id) || '';
  const lines = () => S.products.map((p) => { const ep = store.effectivePrice(shop, p.id); return `<div class="pr-o sale"><span>${esc(p.name)}<small>${m(ep)}${ep !== p.price ? ' (خاص)' : ''}</small></span><input type="number" min="0" step="any" inputmode="decimal" data-q="${p.id}" placeholder="كمية"><input type="number" min="0" step="any" inputmode="decimal" data-pr="${p.id}" value="${ep}"></div>`; }).join('');
  ui.sheet({
    title: 'تسجيل بيع يدوي', tall: true,
    body: `<form class="form" id="sa">
      ${ui.field('العامل', ui.select('wid', [['', 'المالك (بدون عامل)'], ...S.workers.map((w) => [w.id, w.name])], wk))}
      ${ui.field('العميل', ui.select('sid', S.shops.map((s) => [s.id, s.name + ' — ' + communeName(s.commune)]), shop))}
      <div class="fld"><span>الأصناف (الكمية والسعر الفعلي)</span><div class="pr-list" id="lines">${lines()}</div></div>
      <div class="kv big"><span>الإجمالي</span><b id="tot">0</b></div>
      ${ui.field('المدفوع الآن', '<input id="paid" type="number" min="0" step="any" inputmode="decimal" placeholder="الكل">', 'اتركه فارغًا = دفع كامل')}
    </form>`,
    actions: '<button class="btn ghost" data-close>إلغاء</button><button class="btn primary" data-ok>تسجيل</button>',
    onMount(el, ctl) {
      const calc = () => { let t = 0; el.querySelectorAll('[data-q]').forEach((i) => { const q = +i.value || 0; const pr = +el.querySelector(`[data-pr="${i.dataset.q}"]`).value || 0; t += q * pr; }); el.querySelector('#tot').textContent = m(t); return t; };
      el.addEventListener('input', calc);
      el.querySelector('[name=sid]').addEventListener('change', (e) => { shop = e.target.value; const keep = {}; el.querySelectorAll('[data-q]').forEach((i) => (keep[i.dataset.q] = i.value)); el.querySelector('#lines').innerHTML = lines(); el.querySelectorAll('[data-q]').forEach((i) => (i.value = keep[i.dataset.q] || '')); calc(); });
      el.querySelector('[data-ok]').addEventListener('click', () => {
        const ls = []; el.querySelectorAll('[data-q]').forEach((i) => { const q = +i.value; if (q > 0) ls.push({ pid: i.dataset.q, qty: q, price: +el.querySelector(`[data-pr="${i.dataset.q}"]`).value || 0 }); });
        if (!ls.length) return ui.toast('أدخل كمية صنف واحد على الأقل', 'warn');
        const pd = el.querySelector('#paid').value;
        const sh = store.shop(shop);
        store.recordSale({ workerId: el.querySelector('[name=wid]').value, shopId: shop, lines: ls, paid: pd === '' ? null : +pd, lat: sh.lat, lng: sh.lng });
        ctl.close(); ui.toast('تم تسجيل البيع', 'ok');
      });
    },
  });
}

export function paymentForm({ shopId }) {
  const S = store.get();
  const sh = store.shop(shopId); if (!sh) return;
  const bal = store.shopBalance(shopId);
  ui.sheet({
    title: 'تحصيل من ' + sh.name,
    body: `<form class="form"><div class="kv big"><span>المستحق حاليًا</span><b>${m(bal)}</b></div>
      ${ui.field('المبلغ المحصّل', `<input id="amt" type="number" min="0" step="any" inputmode="decimal" value="${bal > 0 ? bal : ''}" autofocus>`)}
      ${ui.field('العامل', ui.select('wid', [['', 'المالك'], ...S.workers.map((w) => [w.id, w.name])], ''))}
      ${ui.field('ملاحظة', '<input id="note">')}</form>`,
    actions: '<button class="btn ghost" data-close>إلغاء</button><button class="btn primary" data-ok>تسجيل الدفعة</button>',
    onMount(el, ctl) {
      el.querySelector('[data-ok]').addEventListener('click', () => {
        const a = +el.querySelector('#amt').value; if (!(a > 0)) return ui.toast('أدخل مبلغًا', 'warn');
        store.recordPayment({ workerId: el.querySelector('[name=wid]').value, shopId, amount: a, note: el.querySelector('#note').value });
        ctl.close(); ui.toast('تم تسجيل ' + m(a), 'ok');
      });
    },
  });
}

export function openCollections() {
  let cf = '';
  ui.openPage({
    key: 'collections', title: 'التحصيل والديون', sub: 'المبالغ المستحقة على العملاء',
    render() {
      const S = store.get(); const bal = store.balances();
      const debtors = S.shops.filter((s) => bal[s.id] > 0 && (!cf || s.commune === cf)).sort((a, b) => bal[b.id] - bal[a.id]);
      const total = debtors.reduce((a, s) => a + bal[s.id], 0);
      const lim = S.settings.debtLimit;
      const pays = store.paymentsFor({}).slice(0, 12);
      return `<div class="kpis">${ui.kpi('إجمالي الديون', m(total), '', total > 0 ? 'warn' : '')}${ui.kpi('عملاء مدينون', debtors.length)}</div>
      ${ui.select('cf', [['', 'كل البلديات'], ...geo.list.map((c) => [c.id, c.ar])], cf, 'data-f="cf"')}
      ${debtors.slice(0, 120).map((s) => `<article class="row" data-d="${s.id}"><span class="pin ${bal[s.id] > lim ? 'warn' : ''}">${ic('wallet')}</span><div class="r-b"><b>${esc(s.name)}</b><small>${esc(communeName(s.commune))}${s.phone ? ' · ' + esc(s.phone) : ''}</small></div><b class="${bal[s.id] > lim ? 'neg' : ''}">${m(bal[s.id])}</b></article>`).join('') || ui.empty('لا ديون مستحقة 🎉', 'wallet')}
      ${pays.length ? `<h4 class="sec">آخر الدفعات</h4>${pays.map((p) => { const sh = store.shop(p.shopId); return `<div class="row"><div class="r-b"><b>${esc(sh ? sh.name : '؟')}</b><small>${dayLabel(dayKey(p.ts))} ${hhmm(p.ts)}</small></div><b class="pos">${m(p.amount)}</b></div>`; }).join('')}` : ''}`;
    },
    bind(root, ctl) {
      root.addEventListener('change', (e) => { if (e.target.dataset.f === 'cf') { cf = e.target.value; ctl.refresh(); } });
      root.addEventListener('click', (e) => { const d = e.target.closest('[data-d]'); if (d) paymentForm({ shopId: d.dataset.d }); });
    },
  });
}
