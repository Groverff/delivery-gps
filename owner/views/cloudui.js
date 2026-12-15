/* واجهة الربط السحابي: بطاقة الإعدادات + بطاقة رمز ربط العامل */
import * as cloud from '../js/cloud.js';
import * as store from '../js/store.js';
import * as ui from '../js/ui.js';
import { esc, hhmm, ago } from '../js/util.js';
import { ic } from '../js/icons.js';

const LABEL = { off: 'غير مربوط', auth: 'يحتاج تسجيل دخول', idle: 'متصل ومحدَّث', syncing: 'يزامن…', offline: 'لا يوجد إنترنت', error: 'تعذّرت المزامنة' };
const KIND = { idle: 'ok', syncing: 'pur', offline: 'warn', error: 'bad', auth: 'warn', off: 'mut' };
const statLine = (c) => `<span class="bdg ${KIND[c.state] || 'mut'}">${LABEL[c.state] || c.state}</span>${c.last ? `<small class="mut"> آخر مزامنة ${hhmm(c.last)} (${ago(c.last)})</small>` : ''}${c.err ? `<p class="mut" style="color:var(--bad);margin-top:6px">${esc(c.err)}</p>` : ''}`;

export function cloudCard() {
  const c = cloud.status(); const s = store.get().settings; const biz = s.business || {};
  let body;
  if (!c.configured) {
    body = `<p class="mut">لربط العمال بتطبيقهم تحتاج مشروع <b>Supabase</b> مجانيًا (خطوات في ملف README). الصق هنا رابط المشروع والمفتاح العام (publishable / anon).</p>
      <form class="form" data-cform>${ui.field('رابط المشروع', '<input data-curl dir="ltr" placeholder="https://xxxx.supabase.co" autocomplete="off">')}${ui.field('المفتاح العام', '<input data-ckey dir="ltr" placeholder="sb_publishable_… أو eyJ…" autocomplete="off">')}</form>
      <div class="actions"><button class="btn primary" data-csave>حفظ</button></div>`;
  } else if (!c.signedIn) {
    body = `<p class="mut">${esc(c.url)}</p>
      <form class="form" data-cform>${ui.field('بريد المالك', '<input data-cemail type="email" dir="ltr" autocomplete="username">')}${ui.field('كلمة السر', '<input data-cpass type="password" dir="ltr" autocomplete="current-password">')}</form>
      <p class="mut">أول مرة؟ اضغط «حساب جديد»: أول حساب يُنشأ يصبح المالك ولا يُقبل غيره.</p>
      <div class="actions"><button class="btn primary" data-clogin>دخول</button><button class="btn ghost" data-cnew>حساب جديد</button><button class="btn ghost" data-cdisc>تغيير المشروع</button></div>
      ${c.err ? `<p class="mut" style="color:var(--bad)">${esc(c.err)}</p>` : ''}`;
  } else {
    const hold = c.hold && c.hold.all;
    body = `<div class="kv"><span>الحالة</span><b data-cstat>${statLine(c)}</b></div>
      <div class="kv"><span>الحساب</span><b dir="ltr">${esc(c.email)}</b></div>
      ${hold ? `<div class="card" style="border-color:var(--warn)"><b>اكتُشف حذف جماعي محليًا (${hold} عنصرًا)</b><p class="mut">لم يُرسل إلى السحابة حمايةً لبياناتك. إن كان مقصودًا فوافق، وإلا فاسترجع من السحابة.</p><div class="actions"><button class="btn danger ghost" data-capprove>موافقة على الحذف</button><button class="btn primary" data-crestore>استرجاع من السحابة</button></div></div>` : ''}
      ${s.demo ? '<p class="mut">البيانات التجريبية لا تُرفع إلى السحابة. احذفها من قسم المحاكاة قبل البدء الفعلي.</p>' : ''}
      <div class="actions"><button class="btn primary" data-csync>${ic('refresh')}مزامنة الآن</button><button class="btn ghost" data-cout>خروج</button><button class="btn ghost" data-cdisc>فصل المشروع</button></div>
      <h4 style="margin-top:14px">بيانات الوصل (تظهر على ورقة العامل)</h4>
      <form class="form">${ui.field('اسم المؤسسة / الموزّع', `<input data-biz="name" value="${esc(biz.name || '')}">`)}
        <div class="two">${ui.field('الهاتف', `<input data-biz="phone" dir="ltr" value="${esc(biz.phone || '')}">`)}${ui.field('العنوان', `<input data-biz="address" value="${esc(biz.address || '')}">`)}</div>
        ${ui.field('ذيل الوصل', `<input data-biz="footer" placeholder="شكرًا لثقتكم" value="${esc(biz.footer || '')}">`)}</form>
      <label class="chk wide ${s.workerPriceEdit !== false ? 'on' : ''}"><input type="checkbox" data-set="workerPriceEdit" ${s.workerPriceEdit !== false ? 'checked' : ''}><span>يسمح للعامل بتعديل سعر البيع<small>إن أُوقف، يبيع العامل بأسعار القائمة فقط</small></span></label>`;
  }
  return `<section class="card" id="cloudCard"><h4>الربط السحابي (تطبيق العمال)</h4>${body}</section>`;
}

export function bindCloud(root, ctl) {
  const $ = (s) => root.querySelector(s);
  const off = cloud.on(() => {
    if (!root.isConnected) { off(); return; }
    const el = $('[data-cstat]'); if (el) el.innerHTML = statLine(cloud.status());
  });
  root.addEventListener('focusin', (e) => { if (e.target.matches && e.target.matches('input')) ctl.frozen = true; });
  root.addEventListener('focusout', () => { ctl.frozen = false; });
  root.addEventListener('change', (e) => {
    const k = e.target.dataset && e.target.dataset.biz;
    if (k) store.updateSettings({ business: { ...(store.get().settings.business || {}), [k]: e.target.value.trim() } });
  });
  root.addEventListener('click', async (e) => {
    const t = (sel) => e.target.closest(sel);
    const run = async (btn, fn) => { btn.disabled = true; try { await fn(); } catch (er) { ui.toast(er.message || 'خطأ', 'warn'); } finally { btn.disabled = false; } };
    let b;
    if ((b = t('[data-csave]'))) { try { cloud.configure($('[data-curl]').value, $('[data-ckey]').value); ctl.frozen = false; ctl.refresh(); } catch (er) { ui.toast(er.message, 'warn'); } }
    else if ((b = t('[data-clogin]')) || (b = t('[data-cnew]'))) {
      const create = b.hasAttribute('data-cnew');
      await run(b, async () => { await cloud.signIn($('[data-cemail]').value, $('[data-cpass]').value, create); ui.toast('تم الربط بنجاح', 'ok'); ctl.frozen = false; ctl.refresh(); });
    } else if ((b = t('[data-csync]'))) { await run(b, async () => { const ok = await cloud.syncNow(); ui.toast(ok ? 'تمت المزامنة' : (cloud.status().err || 'تعذّرت المزامنة'), ok ? 'ok' : 'warn'); }); }
    else if (t('[data-cout]')) { cloud.signOut(); ctl.refresh(); }
    else if (t('[data-cdisc]')) { if (await ui.confirmBox('فصل هذا الجهاز عن المشروع؟ بياناتك المحلية تبقى كما هي.', { ok: 'فصل' })) { cloud.disconnect(); ctl.refresh(); } }
    else if (t('[data-capprove]')) { if (await ui.confirmBox('سيُحذف من السحابة ما حذفته محليًا، وسيفقد العمال الوصول إليه.', { danger: true, ok: 'موافق' })) { await cloud.approveDeletes(); ctl.refresh(); } }
    else if (t('[data-crestore]')) { await cloud.restoreHeld(); ui.toast('استُرجعت البيانات من السحابة', 'ok'); ctl.refresh(); }
  });
}

/** بطاقة رمز الربط داخل ملف العامل */
export function workerLinkCard(wid) {
  const c = cloud.status();
  if (!c.signedIn) return `<section class="card"><h4>ربط تطبيق العامل</h4><p class="mut">لتفعيل تطبيق العامل: الإعدادات ← الربط السحابي.</p></section>`;
  const i = cloud.workerInfo(wid);
  if (!i || !i.code) return `<section class="card"><h4>ربط تطبيق العامل</h4><p class="mut">سيظهر الرمز بعد أول مزامنة.</p><div class="actions"><button class="btn ghost sm" data-wsync>مزامنة الآن</button></div></section>`;
  const code = i.code.slice(0, 5) + ' ' + i.code.slice(5);
  return `<section class="card"><h4>ربط تطبيق العامل</h4>
    <div class="codebox" dir="ltr" data-wcode="${esc(i.code)}">${esc(code)}</div>
    <p class="mut">${i.linked ? `الجهاز مرتبط${i.claimed_at ? ' منذ ' + ago(Date.parse(i.claimed_at)) : ''}.` : 'لم يُربط أي جهاز بعد. أعطِ العامل هذا الرمز ليدخله في تطبيقه.'}</p>
    <div class="actions"><button class="btn ghost sm" data-wcopy>نسخ الرمز</button><button class="btn danger ghost sm" data-wrotate>رمز جديد وفصل الجهاز</button></div></section>`;
}

export async function onWorkerLinkClick(e, wid, ctl) {
  if (e.target.closest('[data-wsync]')) { await cloud.syncNow(); ctl.refresh(); return true; }
  if (e.target.closest('[data-wcopy]')) {
    const el = e.target.closest('.card').querySelector('[data-wcode]');
    try { await navigator.clipboard.writeText(el.dataset.wcode); ui.toast('نُسخ الرمز', 'ok'); } catch (er) { ui.toast('انسخه يدويًا', 'warn'); }
    return true;
  }
  if (e.target.closest('[data-wrotate]')) {
    if (!(await ui.confirmBox('سيُفصل الجهاز الحالي لهذا العامل فورًا ويُنشأ رمز جديد.', { danger: true, ok: 'رمز جديد' }))) return true;
    try { await cloud.rotateCode(wid); ui.toast('تم إنشاء رمز جديد', 'ok'); ctl.refresh(); } catch (er) { ui.toast(er.message, 'warn'); }
    return true;
  }
  return false;
}
