import * as store from '../js/store.js';
import * as ui from '../js/ui.js';
import { ic } from '../js/icons.js';
import { esc, parseCoords, hhmm, dayKey, dayLabel, num } from '../js/util.js';
import { state as geo, communeAt } from '../js/geo.js';
import { communeName, communeColor, KINDS, kindLabel } from '../js/common.js';
import { paymentForm, saleForm } from './sales.js';

const { m } = ui;

export function openShops(arg = {}) {
  let q = '', cf = arg.commune || '', flt = arg.filter || 'all', kf = arg.kind || '';
  ui.openPage({
    key: 'shops', title: 'العملاء', sub: 'المحلات والزبائن',
    actions: `<button class="ib" data-add aria-label="إضافة عميل">${ic('plus')}</button>`,
    render() {
      const S = store.get(); const bal = store.balances();
      const today = dayKey();
      const visited = new Set(store.salesFor({ from: today, to: today }).map((t) => t.shopId));
      let list = S.shops.filter((s) => (!cf || s.commune === cf) && (!kf || (s.kind || 'shop') === kf) && (!q || (s.name + ' ' + s.owner + ' ' + s.address + ' ' + s.phone).toLowerCase().includes(q.toLowerCase())));
      if (flt === 'debt') list = list.filter((s) => bal[s.id] > 0).sort((a, b) => bal[b.id] - bal[a.id]);
      if (flt === 'unvisited') list = list.filter((s) => !visited.has(s.id));
      if (!S.shops.length) return ui.empty('لا يوجد عملاء بعد. أضف أول عميل بتحديد موقعه على الخريطة.', 'store', '<button class="btn primary" data-add>إضافة عميل</button>');
      const zones = geo.list.map((c) => [c.id, c.ar]);
      return `<div class="search">${ic('search')}<input data-keep="q" placeholder="ابحث بالاسم أو الهاتف أو العنوان" value="${esc(q)}"></div>
      <div class="two">${ui.select('cf', [['', 'كل البلديات'], ...zones], cf, 'data-f="cf"')}${ui.select('flt', [['all', 'الكل'], ['debt', 'عليهم دين'], ['unvisited', 'لم يُزاروا اليوم']], flt, 'data-f="flt"')}</div>
      <div class="two">${ui.select('kf', [['', 'كل الأنواع'], ...KINDS], kf, 'data-f="kf"')}<span></span></div>
      <p class="mut cnt">${num(list.length)} عميل${flt === 'debt' ? ' — مجموع الديون ' + m(list.reduce((a, s) => a + Math.max(0, bal[s.id]), 0)) : ''}</p>
      ${list.slice(0, 200).map((s) => `<article class="row" data-s="${s.id}"><span class="pin" style="--c:${communeColor(s.commune)}">${ic('store')}</span><div class="r-b"><b>${esc(s.name)}</b><small>${esc(kindLabel(s.kind))}${s.parentId && store.shop(s.parentId) ? ' · داخل ' + esc(store.shop(s.parentId).name) + (s.unit ? ' (' + esc(s.unit) + ')' : '') : ''} · ${esc(communeName(s.commune))}${s.phone ? ' · ' + esc(s.phone) : ''}${visited.has(s.id) ? ' · ✓ زيارة اليوم' : ''}</small></div>${bal[s.id] > 0 ? `<span class="bdg warn">${m(bal[s.id])}</span>` : ''}</article>`).join('')}${list.length > 200 ? '<p class="mut">عرض أول 200 — استخدم البحث للتضييق</p>' : ''}`;
    },
    bind(root, ctl) {
      root.addEventListener('input', (e) => { if (e.target.dataset.keep === 'q') { q = e.target.value; ctl.refresh(); } });
      root.addEventListener('change', (e) => { const f = e.target.dataset.f; if (f === 'cf') cf = e.target.value; if (f === 'flt') flt = e.target.value; if (f === 'kf') kf = e.target.value; if (f) ctl.refresh(); });
      root.addEventListener('click', (e) => { if (e.target.closest('[data-add]')) return shopForm(); const r = e.target.closest('[data-s]'); if (r) openShop(r.dataset.s); });
    },
  });
}

export function openShop(id) {
  ui.openPage({
    key: 'shop:' + id, title: (store.shop(id) || {}).name || 'عميل', sub: 'ملف العميل',
    actions: `<button class="ib" data-edit aria-label="تعديل">${ic('edit')}</button>`,
    render(ctl) {
      const s = store.shop(id); if (!s) return ui.empty('العميل غير موجود', 'store');
      const S_ = store.get();
      ctl.setTitle(s.name, communeName(s.commune));
      const bal = store.shopBalance(id);
      const sales = store.salesFor({ shopId: id }).slice(0, 30);
      const pays = store.paymentsFor({ shopId: id }).slice(0, 15);
      const tot = store.totals(store.salesFor({ shopId: id }));
      const ov = Object.entries(s.priceOverrides || {}).filter(([, v]) => v !== '' && v != null);
      return `<div class="kpis k3">${ui.kpi('الرصيد المستحق', m(bal), '', bal > 0 ? 'warn' : '')}${ui.kpi('إجمالي المشتريات', m(tot.total))}${ui.kpi('الزيارات', sales.length)}</div>
      <div class="actions"><button class="btn primary" data-nav>${ic('nav')}ملاحة إليه</button><button class="btn ghost" data-pay>${ic('wallet')}تحصيل دفعة</button><button class="btn ghost" data-newsale>${ic('receipt')}تسجيل بيع</button><button class="btn ghost" data-map>${ic('pin')}على الخريطة</button>${s.phone ? `<a class="btn ghost" href="tel:${esc(s.phone)}">${ic('phone')}اتصال</a>` : ''}</div>
      <section class="card"><div class="kv"><span>النوع</span><b>${esc(kindLabel(s.kind))}</b></div>${s.parentId && store.shop(s.parentId) ? `<div class="kv"><span>داخل المول</span><b>${esc(store.shop(s.parentId).name)}${s.unit ? ' · ' + esc(s.unit) : ''}</b></div>` : ''}<div class="kv"><span>البلدية</span><b><i class="dt" style="background:${communeColor(s.commune)}"></i>${esc(communeName(s.commune))}</b></div>${s.owner ? `<div class="kv"><span>المسؤول</span><b>${esc(s.owner)}</b></div>` : ''}${s.address ? `<div class="kv"><span>العنوان</span><b>${esc(s.address)}</b></div>` : ''}<div class="kv"><span>الإحداثيات</span><b dir="ltr">${s.lat.toFixed(5)}, ${s.lng.toFixed(5)}</b></div>${s.notes ? `<div class="kv"><span>ملاحظات</span><b>${esc(s.notes)}</b></div>` : ''}</section>
      ${s.kind === 'mall' ? `<section class="card"><h4>محلات المول</h4>${S_.shops.filter((x) => x.parentId === id).map((x) => `<div class="row" data-sub="${x.id}"><div class="r-b"><b>${esc(x.name)}</b><small>${esc(x.unit || '')}</small></div>${store.shopBalance(x.id) > 0 ? `<span class="bdg warn">${m(store.shopBalance(x.id))}</span>` : ''}</div>`).join('') || '<p class="mut">لا محلات داخل هذا المول بعد</p>'}<div class="actions"><button class="btn ghost" data-addsub>${ic('plus')}إضافة محل داخل المول</button></div></section>` : ''}
      ${ov.length ? `<section class="card"><h4>أسعار خاصة</h4>${ov.map(([pid, v]) => { const p = store.product(pid); return `<div class="row"><div class="r-b"><b>${esc(p ? p.name : '؟')}</b><small>سعر القائمة ${p ? m(p.price) : ''}</small></div><b>${m(v)}</b></div>`; }).join('')}</section>` : ''}
      <section class="card"><h4>آخر المبيعات</h4>${sales.map((t) => { const w = store.worker(t.workerId); return `<div class="row" data-sale="${t.id}"><div class="r-b"><b>${dayLabel(dayKey(t.ts))} · ${hhmm(t.ts)}</b><small>${esc(w ? w.name : '')} · ${t.lines.length} أصناف${t.paid < t.total ? ' · باقي ' + m(t.total - t.paid) : ''}</small></div><b>${m(t.total)}</b></div>`; }).join('') || '<p class="mut">لا مبيعات</p>'}</section>
      ${pays.length ? `<section class="card"><h4>الدفعات المحصّلة</h4>${pays.map((p) => `<div class="row"><div class="r-b"><b>${dayLabel(dayKey(p.ts))} · ${hhmm(p.ts)}</b><small>${esc(p.note || '')}</small></div><b class="ok">${m(p.amount)}</b></div>`).join('')}</section>` : ''}`;
    },
    bind(root) {
      root.addEventListener('click', (e) => {
        if (e.target.closest('[data-edit]')) return shopForm(id);
        if (e.target.closest('[data-nav]')) return ui.go('navMe', id);
        if (e.target.closest('[data-pay]')) return paymentForm({ shopId: id });
        if (e.target.closest('[data-newsale]')) return saleForm({ shopId: id });
        if (e.target.closest('[data-addsub]')) { const mm = store.shop(id); return shopForm(null, { kind: 'shop', parentId: id, lat: mm.lat, lng: mm.lng, commune: mm.commune }); }
        const sub = e.target.closest('[data-sub]'); if (sub) return openShop(sub.dataset.sub);
        const r = e.target.closest('[data-sale]'); if (r) return ui.go('sale', r.dataset.sale);
        if (e.target.closest('[data-map]')) return ui.go('focusShop', id);
      });
    },
  });
}

export function shopForm(id, preset = {}) {
  const S = store.get();
  const c = ui.cur();
  const s = id ? store.shop(id) : { name: '', owner: '', phone: '', address: '', notes: '', lat: null, lng: null, opening: 0, priceOverrides: {}, kind: 'shop', parentId: '', unit: '', ...preset };
  let loc = s.lat != null ? { lat: s.lat, lng: s.lng } : null;
  const prods = S.products.map((p) => `<div class="pr-o"><span>${esc(p.name)}<small>${m(p.price)}</small></span><input type="number" step="any" min="0" inputmode="decimal" data-ov="${p.id}" placeholder="—" value="${s.priceOverrides && s.priceOverrides[p.id] != null ? s.priceOverrides[p.id] : ''}"></div>`).join('');
  const locHtml = () => (loc ? `<b dir="ltr">${loc.lat.toFixed(5)}, ${loc.lng.toFixed(5)}</b><em>${esc(((x) => (x ? 'بلدية ' + x.ar : 'خارج حدود الولاية'))(communeAt(loc.lng, loc.lat)))}</em>` : '<b class="mut">لم يُحدَّد الموقع</b>');
  ui.sheet({
    title: id ? 'تعديل العميل' : 'عميل جديد', tall: true,
    body: `<form class="form" id="sf">
      <div class="two">${ui.field('نوع المكان', ui.select('kind', KINDS, s.kind || 'shop', 'id="kindsel"'))}<div id="parentbox">${ui.field('داخل مول؟', ui.select('parentId', [['', 'ليس داخل مول'], ...S.shops.filter((x) => x.kind === 'mall' && x.id !== id).map((x) => [x.id, x.name])], s.parentId || ''))}</div></div>
      <div id="unitbox">${ui.field('الطابق / رقم المحل داخل المول', ui.input('unit', s.unit || ''))}</div>
      ${ui.field('الاسم', ui.input('name', s.name, 'required'))}
      <div class="two">${ui.field('المسؤول', ui.input('owner', s.owner))}${ui.field('الهاتف', ui.input('phone', s.phone, 'inputmode="tel" dir="ltr"'))}</div>
      ${ui.field('العنوان', ui.input('address', s.address))}
      <div class="fld"><span>الموقع</span><div class="locbox" id="locbox">${locHtml()}</div>
        <div class="btnrow"><button type="button" class="btn ghost sm" data-pick>${ic('pin')}اختيار على الخريطة</button><button type="button" class="btn ghost sm" data-gps>${ic('locate')}موقعي الآن</button><button type="button" class="btn ghost sm" data-paste>${ic('share')}لصق رابط</button></div></div>
      ${ui.field('دين سابق (رصيد افتتاحي ' + c + ')', ui.input('opening', s.opening || '', 'type="number" step="any" inputmode="decimal"'))}
      ${ui.field('ملاحظات', `<textarea name="notes" rows="2">${esc(s.notes)}</textarea>`)}
      <div class="fld"><span>أسعار خاصة بهذا العميل (اختياري)</span><div class="pr-list">${prods || '<p class="mut">لا منتجات</p>'}</div><em>اتركه فارغًا ليُستعمل سعر القائمة.</em></div>
    </form>`,
    actions: `${id ? '<button class="btn danger ghost" data-del>حذف</button>' : ''}<button class="btn ghost" data-close>إلغاء</button><button class="btn primary" data-save>حفظ</button>`,
    onMount(el, ctl) {
      const setLoc = (p) => { loc = p; el.querySelector('#locbox').innerHTML = locHtml(); };
      const syncKind = () => {
        const k = el.querySelector('#kindsel').value; const par = el.querySelector('[name=parentId]').value;
        el.querySelector('#parentbox').hidden = k === 'mall';
        el.querySelector('#unitbox').hidden = k === 'mall' || !par;
      };
      el.querySelector('#kindsel').addEventListener('change', syncKind);
      el.querySelector('[name=parentId]').addEventListener('change', syncKind);
      syncKind();
      el.querySelector('[data-pick]').addEventListener('click', async () => { const p = await ui.go('pickLocation', loc); if (p) setLoc(p); });
      el.querySelector('[data-gps]').addEventListener('click', () => {
        if (!navigator.geolocation) return ui.toast('الموقع غير مدعوم', 'warn');
        navigator.geolocation.getCurrentPosition((p) => setLoc({ lat: p.coords.latitude, lng: p.coords.longitude }), () => ui.toast('تعذّر تحديد موقعك', 'warn'), { enableHighAccuracy: true, timeout: 15000 });
      });
      el.querySelector('[data-paste]').addEventListener('click', async () => {
        let t = ''; try { t = await navigator.clipboard.readText(); } catch (e) { t = prompt('الصق رابط الخريطة أو الإحداثيات'); }
        const p = parseCoords(t); if (p) setLoc(p); else ui.toast('لم أجد إحداثيات في النص', 'warn');
      });
      el.querySelector('[data-save]').addEventListener('click', () => {
        const f = el.querySelector('#sf'); if (!f.reportValidity()) return;
        const fd = new FormData(f);
        const kind = fd.get('kind') || 'shop'; const parentId = kind === 'mall' ? '' : (fd.get('parentId') || '');
        if (!loc && parentId && store.shop(parentId)) { const pm = store.shop(parentId); loc = { lat: pm.lat, lng: pm.lng }; }
        if (!loc) return ui.toast('حدّد موقع العميل أولًا', 'warn');
        const po = {}; el.querySelectorAll('[data-ov]').forEach((i) => { if (i.value !== '' && +i.value >= 0) po[i.dataset.ov] = +i.value; });
        const data = { name: fd.get('name').trim(), owner: fd.get('owner').trim(), phone: fd.get('phone').trim(), address: fd.get('address').trim(), notes: fd.get('notes').trim(), opening: +fd.get('opening') || 0, lat: loc.lat, lng: loc.lng, priceOverrides: po, kind, parentId, unit: parentId ? String(fd.get('unit') || '').trim() : '' };
        if (id) store.updateShop(id, data); else store.addShop(data);
        ctl.close(); ui.toast('تم الحفظ', 'ok');
      });
      const del = el.querySelector('[data-del]');
      if (del) del.addEventListener('click', async () => { if (await ui.confirmBox('حذف هذا العميل؟ تبقى مبيعاته في السجل.', { danger: true, ok: 'حذف' })) { store.delShop(id); ctl.close(); ui.toast('تم الحذف'); ui.closeAll(); } });
    },
  });
}
