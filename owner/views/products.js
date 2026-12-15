import * as store from '../js/store.js';
import * as ui from '../js/ui.js';
import { ic } from '../js/icons.js';
import { esc, num } from '../js/util.js';

const { m } = ui;

export function openProducts() {
  let q = '';
  ui.openPage({
    key: 'products', title: 'الأسعار والمنتجات', sub: 'قائمة الأسعار الأساسية وتكلفة الشراء',
    actions: `<button class="ib" data-add aria-label="إضافة منتج">${ic('plus')}</button>`,
    render() {
      const S = store.get();
      if (!S.products.length) return ui.empty('لا توجد منتجات. أضف موادك (تنظيف وغيرها) مع سعر البيع والتكلفة.', 'tag', '<button class="btn primary" data-add>إضافة منتج</button>');
      const list = S.products.filter((p) => !q || (p.name + ' ' + p.cat + ' ' + (p.company || '')).toLowerCase().includes(q.toLowerCase()));
      const val = S.products.reduce((a, p) => a + (+p.stock || 0) * (+p.cost || 0), 0);
      return `<div class="kpis">${ui.kpi('عدد المنتجات', S.products.length)}${ui.kpi('قيمة مخزون المستودع (بالتكلفة)', m(val))}</div>
      <div class="search">${ic('search')}<input data-keep="q" placeholder="ابحث عن منتج" value="${esc(q)}"></div>
      ${list.map((p) => { const mg = p.price > 0 ? ((p.price - p.cost) / p.price) * 100 : 0; return `<article class="row" data-p="${p.id}"><span class="pin sq">${ic('box')}</span><div class="r-b"><b>${esc(p.name)}</b><small>${esc(p.company || '')}${p.company ? ' · ' : ''}${esc(p.cat || '')}${p.cat ? ' · ' : ''}التكلفة ${m(p.cost)} · هامش ${mg.toFixed(0)}%</small></div><div class="r-r"><b>${m(p.price)}</b><small>${num(p.stock)} ${esc(p.unit)}</small></div></article>`; }).join('')}
      ${store.get().settings.demo ? '<p class="attr">الأسعار الحالية أرقام تجريبية — عدّلها إلى أسعارك الحقيقية.</p>' : ''}`;
    },
    bind(root, ctl) {
      root.addEventListener('input', (e) => { if (e.target.dataset.keep === 'q') { q = e.target.value; ctl.refresh(); } });
      root.addEventListener('click', (e) => { if (e.target.closest('[data-add]')) return productForm(); const r = e.target.closest('[data-p]'); if (r) productForm(r.dataset.p); });
    },
  });
}

export function productForm(id) {
  const p = id ? store.product(id) : { name: '', unit: 'قطعة', price: '', cost: '', stock: 0, min: 0, cat: '', company: '' };
  ui.sheet({
    title: id ? 'تعديل المنتج' : 'منتج جديد',
    body: `<form class="form" id="pf">
      ${ui.field('اسم المنتج', ui.input('name', p.name, 'required'))}
      ${ui.field('الشركة المالكة للسلعة', ui.input('company', p.company || '', 'placeholder="تظهر في وصل العامل"'), 'يُطبع اسمها فوق أصنافها في وصل التسليم')}
      <div class="two">${ui.field('الوحدة', ui.input('unit', p.unit))}${ui.field('الفئة', ui.input('cat', p.cat))}</div>
      <div class="two">${ui.field('سعر البيع (' + ui.cur() + ')', ui.input('price', p.price, 'type="number" step="any" min="0" required inputmode="decimal"'))}${ui.field('سعر التكلفة', ui.input('cost', p.cost, 'type="number" step="any" min="0" inputmode="decimal"'))}</div>
      <div class="two">${ui.field(id ? 'المخزون في المستودع' : 'الكمية الابتدائية', ui.input('stock', p.stock, 'type="number" step="any" min="0" inputmode="decimal"'))}${ui.field('حد التنبيه (أقل كمية)', ui.input('min', p.min, 'type="number" step="any" min="0" inputmode="decimal"'))}</div>
    </form>`,
    actions: `${id ? '<button class="btn danger ghost" data-del>حذف</button>' : ''}<button class="btn ghost" data-close>إلغاء</button><button class="btn primary" data-save>حفظ</button>`,
    onMount(el, ctl) {
      el.querySelector('[data-save]').addEventListener('click', () => {
        const f = el.querySelector('#pf'); if (!f.reportValidity()) return;
        const fd = new FormData(f);
        const d = { name: fd.get('name').trim(), unit: fd.get('unit').trim() || 'قطعة', cat: fd.get('cat').trim(), company: (fd.get('company') || '').trim(), price: +fd.get('price') || 0, cost: +fd.get('cost') || 0, stock: +fd.get('stock') || 0, min: +fd.get('min') || 0 };
        if (id) store.updateProduct(id, d); else store.addProduct(d);
        ctl.close(); ui.toast('تم الحفظ', 'ok');
      });
      const del = el.querySelector('[data-del]');
      if (del) del.addEventListener('click', async () => { if (await ui.confirmBox('حذف المنتج؟ تبقى المبيعات السابقة في السجل.', { danger: true, ok: 'حذف' })) { store.delProduct(id); ctl.close(); } });
    },
  });
}
