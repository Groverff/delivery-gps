import * as store from '../js/store.js';
import * as ui from '../js/ui.js';
import { ic } from '../js/icons.js';
import { esc, dayKey, addDays } from '../js/util.js';
import { state as geo } from '../js/geo.js';
import { communeColor } from '../js/common.js';

const { m } = ui;

export function openZones() {
  const r = ui.newRange('7');
  let q = '';
  ui.openPage({
    key: 'zones', title: 'المناطق', sub: 'بلديات ولاية البليدة (' + geo.list.length + ')',
    actions: `<button class="ib" data-auto aria-label="توزيع تلقائي">${ic('sliders')}</button>`,
    render() {
      const S = store.get(); const st = S.settings;
      if (!geo.list.length) return ui.empty('حدود البلديات غير محمّلة. اتصل بالإنترنت ثم أعد المحاولة من الإعدادات.', 'zones', '<button class="btn primary" data-reload>إعادة التحميل</button>');
      const rows = geo.list.filter((c) => !q || (c.ar + ' ' + c.fr).toLowerCase().includes(q.toLowerCase()))
        .map((c) => ({ c, s: store.communeDay(c.id, r.from, r.to), ws: S.workers.filter((w) => w.communes.includes(c.id)) }));
      const max = Math.max(1, ...rows.map((x) => x.s.total));
      return `${ui.rangeBar(r)}
      <div class="toggles"><label class="chk ${st.extrude ? 'on' : ''}"><input type="checkbox" data-set="extrude" ${st.extrude ? 'checked' : ''}>ارتفاع ثلاثي الأبعاد حسب المبيعات</label><label class="chk ${st.showLabels ? 'on' : ''}"><input type="checkbox" data-set="showLabels" ${st.showLabels ? 'checked' : ''}>أسماء البلديات</label></div>
      <div class="search">${ic('search')}<input data-keep="q" placeholder="ابحث عن بلدية" value="${esc(q)}"></div>
      ${rows.map(({ c, s, ws }) => `<article class="row zrow ${st.hidden[c.id] ? 'dim' : ''}" data-c="${c.id}">
        <label class="sw" style="--c:${communeColor(c.id)}" title="لون البلدية"><input type="color" value="${hex(communeColor(c.id))}" data-color="${c.id}"></label>
        <div class="r-b"><b>${esc(c.ar)}</b><small>${s.shops} عميل · <bdi>${esc(c.fr)}</bdi></small><div class="mini-bar"><i style="width:${(s.total / max) * 100}%;background:${communeColor(c.id)}"></i></div></div>
        <div class="zr-r"><b>${m(s.total)}</b><div class="avs">${ws.map((w) => ui.avatar(w, 'xs')).join('') || '<small class="mut">بلا عامل</small>'}</div></div>
        <button class="ib sm" data-eye="${c.id}" aria-label="إظهار/إخفاء">${ic(st.hidden[c.id] ? 'eyeoff' : 'eye')}</button>
      </article>`).join('')}
      <p class="attr">حدود البلديات: © مساهمو OpenStreetMap (ODbL) عبر حزمة geoalgeria</p>`;
    },
    bind(root, ctl) {
      ui.bindRange(root, r, () => ctl.refresh());
      root.addEventListener('input', (e) => { if (e.target.dataset.keep === 'q') { q = e.target.value; ctl.refresh(); } });
      root.addEventListener('change', (e) => {
        const set = e.target.dataset.set; if (set) { store.updateSettings({ [set]: e.target.checked }); return; }
        const col = e.target.dataset.color; if (col) { const cs = { ...store.settings().colors, [col]: e.target.value }; store.updateSettings({ colors: cs }); }
      });
      root.addEventListener('click', (e) => {
        if (e.target.closest('[data-auto]')) return autoAssign();
        if (e.target.closest('[data-reload]')) return ui.go('reloadBounds');
        if (e.target.closest('.sw')) return;
        const ey = e.target.closest('[data-eye]');
        if (ey) { const h = { ...store.settings().hidden }; h[ey.dataset.eye] = !h[ey.dataset.eye]; if (!h[ey.dataset.eye]) delete h[ey.dataset.eye]; store.updateSettings({ hidden: h }); return; }
        const row = e.target.closest('[data-c]'); if (row) zoneSheet(row.dataset.c);
      });
    },
  });
}
const hex = (c) => {
  if (c[0] === '#') return c.length === 4 ? '#' + [...c.slice(1)].map((x) => x + x).join('') : c;
  const mm = c.match(/hsl\(\s*(\d+)\s+(\d+)%\s+(\d+)%/);
  if (!mm) return '#8b5cf6';
  const h = +mm[1] / 360, s = +mm[2] / 100, l = +mm[3] / 100;
  const f = (n) => { const k = (n + h * 12) % 12; const a = s * Math.min(l, 1 - l); return Math.round(255 * (l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1)))).toString(16).padStart(2, '0'); };
  return '#' + f(0) + f(8) + f(4);
};

function autoAssign() {
  const S = store.get();
  if (!S.workers.length) return ui.toast('أضف عمالًا أولًا', 'warn');
  ui.confirmBox('تقسيم البلديات تلقائيًا بين العمال النشطين حسب الموقع (من الغرب إلى الشرق) بعدد متقارب؟ سيستبدل التوزيع الحالي.', { ok: 'وزّع' }).then((ok) => {
    if (!ok) return;
    const ws = S.workers.filter((w) => w.active);
    const sorted = geo.list.slice().sort((a, b) => a.centroid.lng - b.centroid.lng);
    const per = Math.ceil(sorted.length / ws.length);
    ws.forEach((w, i) => store.updateWorker(w.id, { communes: sorted.slice(i * per, (i + 1) * per).map((c) => c.id) }));
    ui.toast('تم التوزيع', 'ok');
  });
}

export function zoneSheet(cid) {
  const c = geo.byId.get(cid); if (!c) return;
  const S = store.get();
  const today = dayKey();
  const s1 = store.communeDay(cid, today, today), s7 = store.communeDay(cid, addDays(today, -6), today), s30 = store.communeDay(cid, addDays(today, -29), today);
  const shops = S.shops.filter((x) => x.commune === cid);
  ui.sheet({
    title: c.ar, tall: true,
    body: `<p class="mut">${esc(c.fr)}${c.daira ? ' · دائرة ' + esc(c.daira) : ''}</p>
      <div class="kpis k3">${ui.kpi('اليوم', m(s1.total))}${ui.kpi('7 أيام', m(s7.total))}${ui.kpi('30 يومًا', m(s30.total))}</div>
      <div class="fld"><span>العمال المسؤولون</span><div class="chks">${S.workers.map((w) => `<label class="chk ${w.communes.includes(cid) ? 'on' : ''}"><input type="checkbox" data-w="${w.id}" ${w.communes.includes(cid) ? 'checked' : ''}>${ui.avatar(w, 'xs')}${esc(w.name)}</label>`).join('') || '<p class="mut">لا عمال</p>'}</div></div>
      <div class="h-row"><h4>العملاء (${shops.length})</h4></div>
      ${shops.slice(0, 40).map((x) => `<div class="row" data-shop="${x.id}"><div class="r-b"><b>${esc(x.name)}</b><small>${esc(x.address || '')}</small></div>${ic('left')}</div>`).join('') || '<p class="mut">لا عملاء في هذه البلدية</p>'}`,
    actions: '<button class="btn ghost" data-close>إغلاق</button><button class="btn primary" data-show>عرض على الخريطة</button>',
    onMount(el, ctl) {
      el.addEventListener('change', (e) => {
        const wid = e.target.dataset.w; if (!wid) return;
        const w = store.worker(wid); const set = new Set(w.communes); e.target.checked ? set.add(cid) : set.delete(cid);
        store.updateWorker(wid, { communes: [...set] }); e.target.closest('.chk').classList.toggle('on', e.target.checked);
      });
      el.addEventListener('click', (e) => {
        if (e.target.closest('[data-show]')) { ctl.close(); ui.go('focusCommune', cid); return; }
        const sh = e.target.closest('[data-shop]'); if (sh) { ctl.close(); ui.go('shop', sh.dataset.shop); }
      });
    },
  });
}
