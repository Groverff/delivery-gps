import * as store from '../js/store.js';
import * as ui from '../js/ui.js';
import { ic } from '../js/icons.js';
import { esc, hhmm, ago, download } from '../js/util.js';
import { state as geo, loadBoundaries, clearBoundariesCache } from '../js/geo.js';
import { workerStatus, communeName } from '../js/common.js';
import { seedDemo } from '../js/seed.js';
import { resetSim } from '../js/sim.js';
import { cloudCard, bindCloud } from './cloudui.js';

/* ---------- التنبيهات ---------- */
export function openAlerts() {
  ui.openPage({
    key: 'alerts', title: 'التنبيهات', sub: 'ما يحتاج انتباهك الآن', live: 10000,
    render() {
      const list = store.computeAlerts();
      if (!list.length) return ui.empty('لا توجد تنبيهات — كل شيء على ما يرام', 'shield');
      const ico = { offline: 'cloud', idle: 'clock', zone: 'zones', stock: 'box', debt: 'wallet', price: 'tag' };
      return list.map((a) => `<article class="row alert ${a.sev}" data-a="${a.id}"><span class="pin ${a.sev}">${ic(ico[a.kind] || 'alert')}</span><div class="r-b"><b>${esc(a.title)}</b><small>${esc(a.sub || '')}</small></div>${ic('left')}</article>`).join('');
    },
    bind(root) {
      root.addEventListener('click', (e) => {
        const r = e.target.closest('[data-a]'); if (!r) return;
        const a = store.computeAlerts().find((x) => x.id === r.dataset.a); if (!a) return;
        if (a.wid && ['offline', 'idle', 'zone'].includes(a.kind)) ui.go('worker', a.wid);
        else if (a.wid) ui.go('inventory', {});
        else if (a.shopId) ui.go('shop', a.shopId);
        else if (a.saleId) ui.go('sale', a.saleId);
        else if (a.kind === 'stock') ui.go('inventory', {});
      });
    },
  });
}

/* ---------- خريطة آخر تحديث ---------- */
export function openLastUpdate() {
  ui.openPage({
    key: 'lastupdate', title: 'آخر تحديث', sub: 'آخر موقع معروف لكل عامل', live: 3000,
    render() {
      const S = store.get(); const now = Date.now();
      const rows = S.workers.map((w) => ({ w, st: workerStatus(w, now), l: store.liveOf(w.id) })).sort((a, b) => (b.l ? b.l.ts : 0) - (a.l ? a.l.ts : 0));
      return `<div class="actions"><button class="btn primary" data-all>${ic('map')}عرضهم كلهم على الخريطة</button></div>` + rows.map(({ w, st, l }) => `<article class="row" data-w="${w.id}">${ui.avatar(w)}<div class="r-b"><b>${esc(w.name)}</b><small>${l ? hhmm(l.ts) + ' · ' + esc(communeAtName(l)) : 'لا موقع'}</small></div><div class="r-r"><span class="bdg ${st.kind === 'stale' ? 'warn' : st.kind === 'none' || st.kind === 'off' ? 'mut' : 'ok'}">${st.label}</span><small>${st.age}</small></div></article>`).join('') || ui.empty('لا عمال', 'users');
    },
    bind(root) {
      root.addEventListener('click', (e) => { if (e.target.closest('[data-all]')) return ui.go('focusAll'); const r = e.target.closest('[data-w]'); if (r) ui.go('focus', r.dataset.w); });
    },
  });
}
import { communeAt } from '../js/geo.js';
const communeAtName = (l) => { const c = communeAt(l.lng, l.lat); return c ? 'بلدية ' + c.ar : 'خارج الولاية'; };

/* ---------- الإعدادات ---------- */
export function openSettings() {
  ui.openPage({
    key: 'settings', title: 'الإعدادات', sub: 'الخريطة والمحاكاة والنسخ الاحتياطي',
    render() {
      const S = store.get(); const st = S.settings;
      const chk = (k, label, hint = '') => `<label class="chk wide ${st[k] ? 'on' : ''}"><input type="checkbox" data-set="${k}" ${st[k] ? 'checked' : ''}><span>${label}${hint ? `<small>${hint}</small>` : ''}</span></label>`;
      return `<section class="card"><h4>الحساب</h4><form class="form">${ui.field('اسمك', `<input data-text="owner" value="${esc(st.owner)}">`)}${ui.field('العملة', `<input data-text="currency" value="${esc(st.currency)}">`)}</form></section>
      ${cloudCard()}
      <section class="card"><h4>الخريطة</h4>${ui.seg('mapStyle', [['night', 'ليلية بنفسجية'], ['osm', 'عادية'], ['sat', 'قمر صناعي']], st.mapStyle)}${ui.seg('mapLang', [['ar', 'أسماء عربية'], ['fr', 'أسماء لاتينية']], st.mapLang)}
        ${chk('buildings3d', 'مباني ثلاثية الأبعاد')}${chk('terrain', 'تضاريس (يستهلك بيانات)', 'ارتفاع الجبال — مناسب لشريعة وجبال الأطلس البليدي')}${chk('fx', 'مؤثرات المسار المتحركة')}${chk('voice', 'إرشاد صوتي عربي في الملاحة')}</section>
      <section class="card"><h4>التنبيهات</h4><form class="form"><div class="two">${ui.field('اعتبار العامل غير متصل بعد (دقيقة)', `<input type="number" data-num="staleMin" min="1" value="${st.staleMin}">`)}${ui.field('تنبيه التوقف بعد (دقيقة)', `<input type="number" data-num="idleMin" min="1" value="${st.idleMin}">`)}</div>${ui.field('حد الدين المرتفع (' + st.currency + ')', `<input type="number" data-num="debtLimit" min="0" value="${st.debtLimit}">`)}</form></section>
      <section class="card"><h4>المحاكاة التجريبية</h4>${st.demo ? '<p class="mut">عمال تجريبيون يتحركون ويبيعون لعرض النظام. لا علاقة لهم بعمال حقيقيين.</p>' : '<p class="mut">لا توجد بيانات تجريبية.</p>'}
        ${chk('sim', 'تشغيل محاكاة العمال')}${ui.seg('simSpeed', [['1', '1×'], ['4', '4×'], ['10', '10×']], String(st.simSpeed))}
        <div class="actions">${st.demo ? '<button class="btn ghost danger" data-rmdemo>حذف البيانات التجريبية</button>' : '<button class="btn ghost" data-mkdemo>إنشاء بيانات تجريبية</button>'}</div></section>
      <section class="card"><h4>حدود البلديات</h4><p class="mut">الحالة: ${geo.status === 'ready' ? geo.list.length + ' بلدية (' + (geo.source === 'cache' ? 'من ذاكرة الجهاز' : geo.source === 'app' ? 'من التطبيق' : 'من الشبكة') + ')' : geo.status === 'error' ? 'فشل التحميل: ' + esc(geo.error) : geo.status}</p><div class="actions"><button class="btn ghost" data-bounds>${ic('refresh')}إعادة تحميل الحدود</button></div></section>
      <section class="card"><h4>نسخة احتياطية</h4><div class="actions"><button class="btn ghost" data-export>${ic('download')}تصدير كل البيانات</button><button class="btn ghost" data-import>${ic('upload')}استيراد</button><input type="file" accept="application/json" hidden id="imp"></div><p class="mut">البيانات محفوظة داخل متصفح هذا الجهاز فقط. صدّر نسخة بانتظام.</p></section>
      <section class="card"><h4>الخصوصية والتتبع</h4><p class="mut">تتبّع موقع العمال يتطلب إعلامهم وموافقتهم الصريحة. عند بناء نسخة العامل ستظهر له شاشة موافقة واضحة، ولن يرى أي عميل خارج مهامه.</p></section>
      <section class="card"><h4>خطر</h4><div class="actions"><button class="btn danger ghost" data-reset>مسح كل البيانات</button></div></section>
      <p class="attr">© مساهمو OpenStreetMap · OpenFreeMap · OSRM · Esri</p>`;
    },
    bind(root, ctl) {
      bindCloud(root, ctl);
      root.addEventListener('change', async (e) => {
        const t = e.target;
        if (t.dataset.set) { store.updateSettings({ [t.dataset.set]: t.checked }); t.closest('.chk').classList.toggle('on', t.checked); }
        else if (t.dataset.text) store.updateSettings({ [t.dataset.text]: t.value.trim() || (t.dataset.text === 'currency' ? 'دج' : 'المالك') });
        else if (t.dataset.num) store.updateSettings({ [t.dataset.num]: +t.value || 0 });
        else if (t.id === 'imp' && t.files[0]) { try { store.importJSON(await t.files[0].text()); ui.toast('تم الاستيراد', 'ok'); } catch (err) { ui.toast('ملف غير صالح', 'warn'); } }
      });
      ui.bindSeg(root, (n, v) => { if (n === 'simSpeed') store.updateSettings({ simSpeed: +v }); else store.updateSettings({ [n]: v }); });
      root.addEventListener('click', async (e) => {
        if (e.target.closest('[data-export]')) { download('dist-backup-' + new Date().toISOString().slice(0, 10) + '.json', store.exportJSON(), 'application/json'); ui.toast('تم التصدير', 'ok'); }
        else if (e.target.closest('[data-import]')) root.querySelector('#imp').click();
        else if (e.target.closest('[data-bounds]')) ui.go('reloadBounds');
        else if (e.target.closest('[data-rmdemo]')) { if (await ui.confirmBox('حذف العمال والعملاء والمنتجات والمبيعات التجريبية؟', { danger: true, ok: 'حذف' })) { store.removeDemo(); resetSim(); ui.toast('تم الحذف'); } }
        else if (e.target.closest('[data-mkdemo]')) { if (!geo.list.length) return ui.toast('حمّل حدود البلديات أولًا', 'warn'); if (store.get().workers.length && !(await ui.confirmBox('سيُضاف عمال ومنتجات تجريبية إلى بياناتك الحالية. متابعة؟'))) return; seedDemo(); resetSim(); store.updateSettings({ demo: true, demoDismissed: false }); ui.toast('تم إنشاء البيانات التجريبية', 'ok'); }
        else if (e.target.closest('[data-reset]')) { if (await ui.confirmBox('سيُمسح كل شيء: العمال والعملاء والمبيعات والمسارات. لا يمكن التراجع.', { danger: true, ok: 'امسح كل شيء', title: 'تحذير' })) { store.resetAll(); store.updateSettings({ demoDismissed: true }); resetSim(); ui.toast('تم المسح'); } }
      });
    },
  });
}
export { loadBoundaries, clearBoundariesCache, communeName };
