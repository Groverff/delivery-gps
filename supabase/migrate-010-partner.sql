-- ترحيل 010: «بطاقة الشريك» — حساب خاص لكل محل (رقم سري)، دفتر الوصولات وتأكيد الاستلام، تتبّع الطلب،
-- نادي الشركاء (مستويات + قسائم تلقائية)، وتذكير إعادة الطلب. شغّله مرة واحدة (آمن لو أعدته). يتطلب 009 قبله.

-- ---------- الجداول ----------
create table if not exists public.shop_auth (
  shop_id text primary key,
  salt text,
  pin_hash text,
  fails integer not null default 0,
  locked_until bigint not null default 0,
  updated_at timestamptz not null default clock_timestamp()
);
create table if not exists public.shop_sessions (
  th text primary key,
  shop_id text not null,
  ts bigint not null,
  exp bigint not null
);
create index if not exists shop_sessions_shop on public.shop_sessions (shop_id);

create table if not exists public.vouchers (
  id text primary key,
  shop_id text not null,
  ts bigint not null,
  exp bigint not null,
  status text not null default 'active' check (status in ('active', 'reserved', 'used', 'expired', 'void')),
  kind text not null check (kind in ('pct', 'gift')),
  value numeric not null default 0,
  label text not null default '',
  data jsonb not null default '{}',
  updated_at timestamptz not null default clock_timestamp()
);
create index if not exists vouchers_shop on public.vouchers (shop_id, ts desc);
create index if not exists vouchers_upd on public.vouchers (updated_at);
drop trigger if exists vouchers_touch on public.vouchers;
create trigger vouchers_touch before insert or update on public.vouchers for each row execute function public.touch();

alter table public.shop_auth enable row level security;
alter table public.shop_sessions enable row level security;
alter table public.vouchers enable row level security;
drop policy if exists vouchers_owner on public.vouchers;
create policy vouchers_owner on public.vouchers for all using (public.is_owner()) with check (public.is_owner());
revoke all on public.shop_auth from anon, authenticated;
revoke all on public.shop_sessions from anon, authenticated;
revoke all on public.vouchers from anon;

-- ---------- أدوات داخلية ----------
create or replace function public.sha_hex(t text) returns text
language sql immutable as $$ select encode(sha256(convert_to(coalesce(t, ''), 'utf8')), 'hex') $$;

create or replace function public.norm_digits(t text) returns text
language sql immutable as $$
  select regexp_replace(translate(coalesce(t, ''), '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹', '01234567890123456789'), '[^0-9]', '', 'g')
$$;

create or replace function public.shop_phone4(sh public.shops) returns text
language sql immutable as $$
  select case when char_length(public.norm_digits(sh.data ->> 'phone')) >= 4 then right(public.norm_digits(sh.data ->> 'phone'), 4) else '' end
$$;

create or replace function public.shop_new_session(p_shop text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_tok text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_t bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  delete from public.shop_sessions where shop_id = p_shop and exp < v_t;
  delete from public.shop_sessions where th in (select th from public.shop_sessions where shop_id = p_shop order by ts desc offset 7);
  insert into public.shop_sessions (th, shop_id, ts, exp) values (public.sha_hex(v_tok), p_shop, v_t, v_t + 60::bigint * 86400000);
  return v_tok;
end $$;

create or replace function public.shop_by_token(p_token text) returns public.shops
language plpgsql stable security definer set search_path = public as $$
declare sh public.shops; v_t bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  if coalesce(char_length(p_token), 0) < 32 or char_length(p_token) > 128 then raise exception 'bad_session'; end if;
  select s.* into sh from public.shops s join public.shop_sessions x on x.shop_id = s.id
   where x.th = public.sha_hex(p_token) and x.exp > v_t and not s.deleted;
  if not found then raise exception 'bad_session'; end if;
  return sh;
end $$;

-- إعدادات النادي من settings.loyalty بعد التنقية (أي خلل ⇒ النادي مغلق)
create or replace function public.club_cfg() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  raw jsonb; t jsonb; r jsonb; v_tiers jsonb := '[]'::jsonb; v_rew jsonb := '[]'::jsonb;
  v_kind text; v_val numeric; v_lab text; v_days int;
begin
  select v -> 'loyalty' into raw from public.settings where k = 'shared';
  if raw is null or jsonb_typeof(raw) <> 'object' then
    return jsonb_build_object('on', false, 'tiers', '[]'::jsonb, 'rewards', '[]'::jsonb);
  end if;
  for t in select * from jsonb_array_elements(case when jsonb_typeof(raw -> 'tiers') = 'array' then raw -> 'tiers' else '[]'::jsonb end) loop
    if jsonb_typeof(t) = 'object' and btrim(coalesce(t ->> 'name', '')) <> '' and coalesce(nullif(t ->> 'min', '')::numeric, -1) >= 0 then
      v_tiers := v_tiers || jsonb_build_array(jsonb_build_object('name', left(btrim(t ->> 'name'), 24), 'min', (t ->> 'min')::numeric));
    end if;
  end loop;
  select coalesce(jsonb_agg(x order by (x ->> 'min')::numeric), '[]'::jsonb) into v_tiers from jsonb_array_elements(v_tiers) x;
  for r in select * from jsonb_array_elements(case when jsonb_typeof(raw -> 'rewards') = 'array' then raw -> 'rewards' else '[]'::jsonb end) loop
    continue when jsonb_typeof(r) <> 'object';
    continue when coalesce(r ->> 'id', '') !~ '^[a-z0-9]{1,12}$';
    continue when coalesce(nullif(r ->> 'at', '')::numeric, 0) <= 0;
    continue when coalesce(r ->> 'kind', '') not in ('pct', 'gift');
    continue when exists (select 1 from jsonb_array_elements(v_rew) y where y ->> 'id' = r ->> 'id');
    v_kind := r ->> 'kind';
    v_val := case when v_kind = 'pct' then least(greatest(coalesce(nullif(r ->> 'value', '')::numeric, 0), 0), 50) else 0 end;
    continue when v_kind = 'pct' and v_val <= 0;
    v_lab := left(btrim(coalesce(r ->> 'label', '')), 80);
    if v_lab = '' then v_lab := case when v_kind = 'pct' then 'خصم ' || v_val || '% على طلبك القادم' else 'هدية من الشركة' end; end if;
    v_days := least(greatest(coalesce(nullif(r ->> 'days', '')::int, 30), 1), 120);
    v_rew := v_rew || jsonb_build_array(jsonb_build_object('id', r ->> 'id', 'at', (r ->> 'at')::numeric, 'kind', v_kind, 'value', v_val, 'label', v_lab, 'days', v_days));
  end loop;
  select coalesce(jsonb_agg(x order by (x ->> 'at')::numeric), '[]'::jsonb) into v_rew from jsonb_array_elements(v_rew) x;
  return jsonb_build_object('on', coalesce((raw ->> 'on')::boolean, false), 'tiers', v_tiers, 'rewards', v_rew);
exception when others then
  return jsonb_build_object('on', false, 'tiers', '[]'::jsonb, 'rewards', '[]'::jsonb);
end $$;

create or replace function public.club_month_start() returns bigint
language sql stable as $$
  select (extract(epoch from (date_trunc('month', now() at time zone 'Africa/Algiers') at time zone 'Africa/Algiers')) * 1000)::bigint
$$;

-- وضع المحل في النادي هذا الشهر: المشتريات، المستوى، التالي، والمكافآت
create or replace function public.club_status(sh public.shops) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  cfg jsonb := public.club_cfg();
  v_spent numeric; v_tier jsonb; v_next jsonb; v_rews jsonb; v_nr jsonb;
begin
  select coalesce(sum(total), 0) into v_spent from public.sales where shop_id = sh.id and not deleted and ts >= public.club_month_start();
  select t into v_tier from jsonb_array_elements(cfg -> 'tiers') t where (t ->> 'min')::numeric <= v_spent order by (t ->> 'min')::numeric desc limit 1;
  select jsonb_build_object('name', t ->> 'name', 'min', (t ->> 'min')::numeric, 'left', greatest((t ->> 'min')::numeric - v_spent, 0)) into v_next
    from jsonb_array_elements(cfg -> 'tiers') t where (t ->> 'min')::numeric > v_spent order by (t ->> 'min')::numeric limit 1;
  select coalesce(jsonb_agg(r || jsonb_build_object('reached', v_spent >= (r ->> 'at')::numeric, 'left', greatest((r ->> 'at')::numeric - v_spent, 0)) order by (r ->> 'at')::numeric), '[]'::jsonb)
    into v_rews from jsonb_array_elements(cfg -> 'rewards') r;
  select r into v_nr from jsonb_array_elements(v_rews) r where not (r ->> 'reached')::boolean order by (r ->> 'at')::numeric limit 1;
  return jsonb_build_object(
    'on', cfg -> 'on', 'month', to_char(now() at time zone 'Africa/Algiers', 'YYYY-MM'), 'spent', round(v_spent, 2),
    'tier', v_tier, 'next', v_next, 'tiers', cfg -> 'tiers', 'rewards', v_rews, 'nextReward', v_nr);
end $$;

-- إصدار قسائم المكافآت التي بلغها المحل هذا الشهر (مرة واحدة لكل مكافأة في الشهر)
create or replace function public.loyalty_sync(p_shop text) returns void
language plpgsql security definer set search_path = public as $$
declare
  sh public.shops; cs jsonb; r jsonb; v_m text; v_t bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  select * into sh from public.shops where id = p_shop and not deleted;
  if not found then return; end if;
  update public.vouchers set status = 'expired' where shop_id = p_shop and status = 'active' and exp < v_t;
  cs := public.club_status(sh);
  if not coalesce((cs ->> 'on')::boolean, false) then return; end if;
  v_m := cs ->> 'month';
  for r in select * from jsonb_array_elements(cs -> 'rewards') loop
    if (r ->> 'reached')::boolean then
      insert into public.vouchers (id, shop_id, ts, exp, kind, value, label, data)
      values ('lv-' || p_shop || '-' || replace(v_m, '-', '') || '-' || (r ->> 'id'), p_shop, v_t,
              v_t + (r ->> 'days')::bigint * 86400000, r ->> 'kind', (r ->> 'value')::numeric, r ->> 'label',
              jsonb_build_object('auto', true, 'reward', r ->> 'id', 'month', v_m, 'at', (r ->> 'at')::numeric))
      on conflict (id) do nothing;
    end if;
  end loop;
end $$;

-- وتيرة شراء المحل: عدد أيام الشراء، الوسيط بين شراءين، منذ كم يوم، وهل حان وقت الطلب
create or replace function public.shop_cadence(p_shop text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_t bigint := (extract(epoch from now()) * 1000)::bigint;
  today date := public.alg_day((extract(epoch from now()) * 1000)::bigint)::date;
  r record; v_since int;
begin
  select count(*) as n, max(g.day::date) as last_day,
         percentile_cont(0.5) within group (order by g.gap) filter (where g.gap is not null) as med
    into r
    from (select d.day, d.day::date - lag(d.day::date) over (order by d.day) as gap
            from (select distinct public.alg_day(s.ts) as day from public.sales s
                   where s.shop_id = p_shop and not s.deleted and s.total > 0 and s.ts > v_t - 150::bigint * 86400000) d) g;
  if r.n = 0 then return jsonb_build_object('n', 0, 'due', false); end if;
  v_since := today - r.last_day;
  return jsonb_build_object('n', r.n, 'last', r.last_day, 'since', v_since, 'gap', case when r.med is null then null else round(r.med::numeric, 1) end,
    'due', r.n >= 3 and r.med is not null and v_since >= greatest(round(r.med * 0.8), 2));
end $$;

-- تطبيق قسيمة على سلة جاهزة: خصم نسبة على كل سطر مدفوع، أو هدية تُرفق فقط
create or replace function public.apply_voucher(p_cart jsonb, p_v jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare v_pct numeric; v_lines jsonb; v_total numeric; v_old numeric := (p_cart ->> 'total')::numeric; v_vv jsonb;
begin
  if p_v is null or jsonb_typeof(p_v) <> 'object' then return p_cart; end if;
  if p_v ->> 'kind' <> 'pct' then
    v_vv := (p_v - 'savings') || jsonb_build_object('savings', 0);
    return p_cart || jsonb_build_object('voucher', v_vv, 'req', (p_cart -> 'req') || jsonb_build_object('voucher', p_v - 'savings'));
  end if;
  v_pct := least(greatest(coalesce((p_v ->> 'value')::numeric, 0), 0), 50);
  with src as (select l, o from jsonb_array_elements(p_cart -> 'lines') with ordinality as x(l, o)),
  nl as (
    select o, case when (l ->> 'price')::numeric > 0
                   then l || jsonb_build_object('price', round((l ->> 'price')::numeric * (1 - v_pct / 100), 2), 'vpct', v_pct)
                   else l end as l2
      from src)
  select coalesce(jsonb_agg(l2 order by o), '[]'::jsonb), coalesce(sum((l2 ->> 'qty')::numeric * (l2 ->> 'price')::numeric), 0)
    into v_lines, v_total from nl;
  v_total := round(v_total, 2);
  v_vv := (p_v - 'savings') || jsonb_build_object('savings', greatest(round(v_old - v_total, 2), 0));
  return p_cart || jsonb_build_object(
    'lines', v_lines, 'total', v_total,
    'savings', greatest(round((p_cart ->> 'listTotal')::numeric - v_total, 2), 0),
    'voucher', v_vv, 'req', (p_cart -> 'req') || jsonb_build_object('voucher', p_v - 'savings'));
end $$;

-- التحقق من قسيمة المحل (تتطلب جلسة «حسابي» لنفس المحل). p_lock = تُقفل للحجز.
create or replace function public.resolve_voucher(p_shop public.shops, p_token text, p_vid text, p_lock boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare tsh public.shops; v public.vouchers; v_t bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  if coalesce(btrim(p_vid), '') = '' then return null; end if;
  tsh := public.shop_by_token(p_token);
  if tsh.id <> p_shop.id then raise exception 'bad_session'; end if;
  if p_lock then
    select * into v from public.vouchers where id = p_vid and shop_id = p_shop.id for update;
  else
    select * into v from public.vouchers where id = p_vid and shop_id = p_shop.id;
  end if;
  if not found then raise exception 'bad_voucher'; end if;
  if v.status <> 'active' or v.exp < v_t then raise exception 'voucher_unavailable'; end if;
  return jsonb_build_object('id', v.id, 'kind', v.kind, 'value', v.value, 'label', v.label);
end $$;

-- ---------- المحل: الرقم السري والجلسة ----------
create or replace function public.s_acct_state(p_code text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare sh public.shops; a public.shop_auth;
begin
  select * into sh from public.shops where qcode = upper(btrim(coalesce(p_code, ''))) and not deleted;
  if not found then raise exception 'bad_code'; end if;
  select * into a from public.shop_auth where shop_id = sh.id;
  return jsonb_build_object('pin', coalesce(a.pin_hash is not null, false), 'canSet', public.shop_phone4(sh) <> '',
    'locked', coalesce(a.locked_until > (extract(epoch from now()) * 1000)::bigint, false));
end $$;

-- أول مرة: يكتب آخر 4 أرقام من هاتفه المسجّل عندنا ثم يختار رقمه السري (4–6 أرقام). الأخطاء تُرجَع كقيمة ليُحفظ عدّاد المحاولات.
create or replace function public.s_set_pin(p_code text, p_last4 text, p_pin text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  sh public.shops; a public.shop_auth; v_pin text := public.norm_digits(p_pin); v_t bigint := (extract(epoch from now()) * 1000)::bigint;
  v_salt text; v_f integer;
begin
  select * into sh from public.shops where qcode = upper(btrim(coalesce(p_code, ''))) and not deleted;
  if not found then raise exception 'bad_code'; end if;
  if v_pin !~ '^[0-9]{4,6}$' then return jsonb_build_object('ok', false, 'error', 'bad_pin_format'); end if;
  insert into public.shop_auth (shop_id) values (sh.id) on conflict do nothing;
  select * into a from public.shop_auth where shop_id = sh.id for update;
  if a.locked_until > v_t then return jsonb_build_object('ok', false, 'error', 'locked', 'until', a.locked_until); end if;
  if a.pin_hash is not null then return jsonb_build_object('ok', false, 'error', 'pin_exists'); end if;
  if public.shop_phone4(sh) = '' then return jsonb_build_object('ok', false, 'error', 'no_phone'); end if;
  if public.norm_digits(p_last4) <> public.shop_phone4(sh) then
    v_f := a.fails + 1;
    if v_f >= 5 then
      update public.shop_auth set fails = 0, locked_until = v_t + 900000, updated_at = clock_timestamp() where shop_id = sh.id;
      return jsonb_build_object('ok', false, 'error', 'locked', 'until', v_t + 900000);
    end if;
    update public.shop_auth set fails = v_f, updated_at = clock_timestamp() where shop_id = sh.id;
    return jsonb_build_object('ok', false, 'error', 'bad_last4', 'left', 5 - v_f);
  end if;
  v_salt := replace(gen_random_uuid()::text, '-', '');
  update public.shop_auth set salt = v_salt, pin_hash = public.sha_hex(v_salt || ':' || sh.id || ':' || v_pin), fails = 0, locked_until = 0,
         updated_at = clock_timestamp() where shop_id = sh.id;
  return jsonb_build_object('ok', true, 'token', public.shop_new_session(sh.id));
end $$;

create or replace function public.s_login(p_code text, p_pin text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  sh public.shops; a public.shop_auth; v_pin text := public.norm_digits(p_pin); v_t bigint := (extract(epoch from now()) * 1000)::bigint; v_f integer;
begin
  select * into sh from public.shops where qcode = upper(btrim(coalesce(p_code, ''))) and not deleted;
  if not found then raise exception 'bad_code'; end if;
  select * into a from public.shop_auth where shop_id = sh.id for update;
  if not found or a.pin_hash is null then return jsonb_build_object('ok', false, 'error', 'no_pin'); end if;
  if a.locked_until > v_t then return jsonb_build_object('ok', false, 'error', 'locked', 'until', a.locked_until); end if;
  if public.sha_hex(a.salt || ':' || sh.id || ':' || v_pin) <> a.pin_hash then
    v_f := a.fails + 1;
    if v_f >= 5 then
      update public.shop_auth set fails = 0, locked_until = v_t + 900000, updated_at = clock_timestamp() where shop_id = sh.id;
      return jsonb_build_object('ok', false, 'error', 'locked', 'until', v_t + 900000);
    end if;
    update public.shop_auth set fails = v_f, updated_at = clock_timestamp() where shop_id = sh.id;
    return jsonb_build_object('ok', false, 'error', 'bad_pin', 'left', 5 - v_f);
  end if;
  update public.shop_auth set fails = 0, updated_at = clock_timestamp() where shop_id = sh.id;
  return jsonb_build_object('ok', true, 'token', public.shop_new_session(sh.id));
end $$;

create or replace function public.s_logout(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  delete from public.shop_sessions where th = public.sha_hex(p_token);
  return jsonb_build_object('ok', true);
end $$;

-- ---------- المحل: «حسابي» ----------
create or replace function public.s_account(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  sh public.shops; v_t bigint := (extract(epoch from now()) * 1000)::bigint; st jsonb;
  bal numeric; v_bons jsonb; v_pays jsonb; v_ords jsonb; v_vs jsonb; v_last jsonb; v_lastbon text;
begin
  sh := public.shop_by_token(p_token);
  perform public.loyalty_sync(sh.id);
  select coalesce(v, '{}'::jsonb) into st from public.settings where k = 'shared';
  st := coalesce(st, '{}'::jsonb);

  bal := round(coalesce((sh.data ->> 'opening')::numeric, 0)
    + coalesce((select sum(total - paid) from public.sales where shop_id = sh.id and not deleted), 0)
    - coalesce((select sum(amount) from public.payments where shop_id = sh.id and not deleted), 0), 2);

  select coalesce(jsonb_agg(jsonb_build_object(
      'id', x.id, 'no', coalesce(x.data ->> 'receiptNo', ''), 'ts', x.ts, 'total', x.total, 'paid', x.paid,
      'worker', coalesce(w.data ->> 'name', ''), 'inv', coalesce(x.data ->> 'invoiceNo', ''), 'ack', x.data -> 'shopAck',
      'lines', (select coalesce(jsonb_agg(jsonb_build_object('name', l ->> 'name', 'qty', (l ->> 'qty')::numeric, 'price', (l ->> 'price')::numeric) order by o), '[]'::jsonb)
                  from jsonb_array_elements(coalesce(x.data -> 'lines', '[]'::jsonb)) with ordinality as t(l, o))
    ) order by x.ts desc), '[]'::jsonb)
    into v_bons
    from (select * from public.sales where shop_id = sh.id and not deleted order by ts desc limit 40) x
    left join public.workers w on w.id = x.worker_id;

  select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'ts', x.ts, 'amount', x.amount, 'note', coalesce(x.data ->> 'note', '')) order by x.ts desc), '[]'::jsonb)
    into v_pays from (select * from public.payments where shop_id = sh.id and not deleted order by ts desc limit 30) x;

  select coalesce(jsonb_agg(jsonb_build_object(
      'id', x.id, 'no', x.no, 'ts', x.ts, 'status', x.status, 'total', x.total, 'day', x.day,
      'worker', case when x.status in ('accepted', 'delivered') then coalesce(w.data ->> 'name', '') else '' end,
      'acceptedAt', x.data -> 'acceptedAt', 'deliveredAt', x.data -> 'deliveredAt', 'reason', coalesce(x.data ->> 'reason', ''),
      'voucher', x.data -> 'voucher', 'savings', x.data -> 'savings', 'req', x.data -> 'req',
      'lines', (select coalesce(jsonb_agg(jsonb_build_object('name', l ->> 'name', 'qty', (l ->> 'qty')::numeric, 'price', (l ->> 'price')::numeric)), '[]'::jsonb)
                  from jsonb_array_elements(coalesce(x.data -> 'lines', '[]'::jsonb)) l)
    ) order by x.ts desc), '[]'::jsonb)
    into v_ords
    from (select * from public.orders where shop_id = sh.id order by ts desc limit 12) x
    left join public.workers w on w.id = x.worker_id;

  select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'kind', v.kind, 'value', v.value, 'label', v.label, 'exp', v.exp, 'status', v.status, 'ts', v.ts,
                                               'orderNo', (select o.no from public.orders o where o.id = v.data ->> 'orderId')) order by v.ts desc), '[]'::jsonb)
    into v_vs
    from (select * from public.vouchers where shop_id = sh.id and (status in ('active', 'reserved') or (status = 'used' and ts > v_t - 90::bigint * 86400000))
           order by ts desc limit 12) v;

  select x.id into v_lastbon from public.sales x where x.shop_id = sh.id and not x.deleted and x.total > 0 order by x.ts desc limit 1;
  select coalesce(jsonb_agg(jsonb_build_object('pid', q.pid, 'qty', q.qty)), '[]'::jsonb) into v_last
    from (select l ->> 'pid' as pid, sum((l ->> 'qty')::numeric) as qty
            from public.sales x, jsonb_array_elements(coalesce(x.data -> 'lines', '[]'::jsonb)) l
           where x.id = v_lastbon and coalesce((l ->> 'price')::numeric, 0) > 0 group by 1) q;

  return jsonb_build_object(
    'now', v_t,
    'shop', jsonb_build_object('name', sh.data ->> 'name', 'owner', coalesce(sh.data ->> 'owner', ''), 'phone', coalesce(sh.data ->> 'phone', ''),
                               'address', coalesce(sh.data ->> 'address', ''), 'pending', coalesce(sh.data ->> 'pending', '') = 'true'),
    'business', jsonb_build_object('name', coalesce(st #>> '{business,name}', ''), 'phone', coalesce(st #>> '{business,phone}', '')),
    'currency', coalesce(st ->> 'currency', 'دج'),
    'balance', bal, 'bons', v_bons, 'payments', v_pays, 'orders', v_ords, 'vouchers', v_vs,
    'club', public.club_status(sh), 'cadence', public.shop_cadence(sh.id),
    'reorder', jsonb_build_object('items', v_last, 'bon', (select coalesce(x.data ->> 'receiptNo', '') from public.sales x where x.id = v_lastbon)));
end $$;

-- تأكيد استلام وصل (ok) أو إبلاغ عن ملاحظة (issue) — يصل المالك
create or replace function public.s_confirm_bon(p_token text, p_sale text, p_action text, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare sh public.shops; v_note text := left(btrim(coalesce(p_note, '')), 300); v_ack jsonb; v_t bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  sh := public.shop_by_token(p_token);
  if coalesce(p_action, '') not in ('ok', 'issue') then raise exception 'bad_action'; end if;
  if p_action = 'issue' and char_length(v_note) < 3 then raise exception 'note_required'; end if;
  perform 1 from public.sales where id = p_sale and shop_id = sh.id and not deleted for update;
  if not found then raise exception 'no_such_bon'; end if;
  v_ack := jsonb_build_object('kind', p_action, 'at', v_t, 'note', case when p_action = 'issue' then v_note else '' end);
  update public.sales set data = data || jsonb_build_object('shopAck', v_ack) where id = p_sale;
  return jsonb_build_object('ok', true, 'ack', v_ack);
end $$;

-- ---------- الطلب (تحديث 009): يقبل جلسة المحل وقسيمة ----------
drop function if exists public.s_quote(text, jsonb, jsonb);
create or replace function public.s_quote(p_code text, p_items jsonb, p_bundles jsonb, p_token text default null, p_voucher text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare sh public.shops; v_r jsonb; v_mo numeric; v_v jsonb;
begin
  select * into sh from public.shops where qcode = upper(btrim(coalesce(p_code, ''))) and not deleted;
  if not found then raise exception 'bad_code'; end if;
  v_v := public.resolve_voucher(sh, p_token, p_voucher, false);
  v_r := public.apply_voucher(public.price_cart(sh, p_items, p_bundles, true), v_v);
  v_mo := coalesce(nullif((select v ->> 'orderMin' from public.settings where k = 'shared'), '')::numeric, 0);
  return v_r || jsonb_build_object('minOrder', v_mo);
end $$;

drop function if exists public.s_order(text, jsonb, jsonb, text, text);
create or replace function public.s_order(p_code text, p_items jsonb, p_bundles jsonb, p_note text default '', p_req text default '', p_token text default null, p_voucher text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  sh public.shops; v_r jsonb; v_mo numeric; v_yr text; v_seq bigint; v_id text; v_no text; ex public.orders; v_v jsonb;
  v_req text := left(btrim(coalesce(p_req, '')), 64);
  v_t bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  select * into sh from public.shops where qcode = upper(btrim(coalesce(p_code, ''))) and not deleted;
  if not found then raise exception 'bad_code'; end if;
  if v_req <> '' then
    select * into ex from public.orders where shop_id = sh.id and data ->> 'req_id' = v_req;
    if found then return jsonb_build_object('id', ex.id, 'no', ex.no, 'total', ex.total, 'dup', true); end if;
  end if;
  v_v := public.resolve_voucher(sh, p_token, p_voucher, true);
  v_r := public.apply_voucher(public.price_cart(sh, p_items, p_bundles, true), v_v);
  if jsonb_array_length(v_r -> 'lines') = 0 then raise exception 'empty_cart'; end if;
  v_mo := coalesce(nullif((select v ->> 'orderMin' from public.settings where k = 'shared'), '')::numeric, 0);
  if (v_r ->> 'total')::numeric < v_mo then raise exception 'below_min'; end if;
  if (select count(*) from public.orders where shop_id = sh.id and status = 'new') >= 5 then raise exception 'too_many_orders'; end if;
  if (select count(*) from public.orders where status = 'new') >= 300 then raise exception 'busy'; end if;
  v_yr := substr(public.alg_day(v_t), 1, 4);
  insert into public.counters as ct (k, n) values ('ord-' || v_yr, 1)
  on conflict (k) do update set n = ct.n + 1 returning ct.n into v_seq;
  v_no := 'ORD-' || v_yr || '-' || lpad(v_seq::text, 4, '0');
  v_id := gen_random_uuid()::text;
  insert into public.orders (id, no, shop_id, ts, status, total, data) values (v_id, v_no, sh.id, v_t, 'new', (v_r ->> 'total')::numeric,
    jsonb_build_object('lines', v_r -> 'lines', 'req', v_r -> 'req', 'listTotal', v_r -> 'listTotal', 'savings', v_r -> 'savings',
      'note', left(btrim(coalesce(p_note, '')), 500), 'source', 'qr', 'req_id', v_req,
      'shop', jsonb_build_object('name', sh.data ->> 'name', 'owner', coalesce(sh.data ->> 'owner', ''), 'phone', coalesce(sh.data ->> 'phone', ''),
                                 'address', coalesce(sh.data ->> 'address', ''), 'pending', coalesce(sh.data ->> 'pending', '') = 'true'))
    || case when v_v is null then '{}'::jsonb else jsonb_build_object('voucher', v_r -> 'voucher') end);
  if v_v is not null then
    update public.vouchers set status = 'reserved', data = data || jsonb_build_object('orderId', v_id, 'orderNo', v_no) where id = v_v ->> 'id';
  end if;
  return jsonb_build_object('id', v_id, 'no', v_no, 'total', (v_r ->> 'total')::numeric);
end $$;

-- تعديل المالك لكميات الطلب يحافظ على القسيمة
create or replace function public.o_set_order(p_id text, p_items jsonb, p_bundles jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_o public.orders; sh public.shops; v_r jsonb;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  select * into v_o from public.orders where id = p_id for update;
  if not found then raise exception 'no_such_order'; end if;
  if v_o.status <> 'new' then raise exception 'order_not_new'; end if;
  select * into sh from public.shops where id = v_o.shop_id;
  if not found then raise exception 'no_such_shop'; end if;
  v_r := public.apply_voucher(public.price_cart(sh, p_items, p_bundles, false), v_o.data -> 'voucher');
  if jsonb_array_length(v_r -> 'lines') = 0 then raise exception 'empty_order'; end if;
  update public.orders set total = (v_r ->> 'total')::numeric,
    data = data || jsonb_build_object('lines', v_r -> 'lines', 'req', v_r -> 'req', 'listTotal', v_r -> 'listTotal', 'savings', v_r -> 'savings', 'edited', true)
         || case when v_r ? 'voucher' then jsonb_build_object('voucher', v_r -> 'voucher') else '{}'::jsonb end
   where id = p_id;
  return jsonb_build_object('ok', true, 'total', (v_r ->> 'total')::numeric);
end $$;

-- ---------- المحرّكات (triggers) ----------
-- بعد كل بيع جديد: أصدر مكافآت النادي، واعتبر قسيمة الطلب «مستعملة». لا تُفشل البيع أبدًا.
create or replace function public.sales_club_ai() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_vid text;
begin
  begin
    if new.shop_id is not null then perform public.loyalty_sync(new.shop_id); end if;
    if coalesce(new.data ->> 'orderId', '') <> '' then
      select o.data -> 'voucher' ->> 'id' into v_vid from public.orders o where o.id = new.data ->> 'orderId' and o.shop_id = new.shop_id;
      if v_vid is not null then
        update public.vouchers set status = 'used', data = data || jsonb_build_object('usedAt', new.ts, 'saleId', new.id)
         where id = v_vid and shop_id = new.shop_id and status in ('reserved', 'active');
      end if;
    end if;
  exception when others then null;
  end;
  return null;
end $$;
drop trigger if exists sales_club_ai on public.sales;
create trigger sales_club_ai after insert on public.sales for each row execute function public.sales_club_ai();

-- رفض الطلب يُحرّر القسيمة المحجوزة
create or replace function public.orders_club_au() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  begin
    if new.status = 'rejected' and old.status <> 'rejected' and new.data -> 'voucher' ->> 'id' is not null then
      update public.vouchers set status = case when exp < (extract(epoch from now()) * 1000)::bigint then 'expired' else 'active' end,
             data = data - 'orderId' - 'orderNo'
       where id = new.data -> 'voucher' ->> 'id' and status = 'reserved';
    end if;
  exception when others then null;
  end;
  return null;
end $$;
drop trigger if exists orders_club_au on public.orders;
create trigger orders_club_au after update of status on public.orders for each row execute function public.orders_club_au();

-- ---------- المالك ----------
create or replace function public.o_shop_club(p_shop text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sh public.shops; a public.shop_auth; v_vs jsonb;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  select * into sh from public.shops where id = p_shop and not deleted;
  if not found then raise exception 'no_such_shop'; end if;
  perform public.loyalty_sync(sh.id);
  select * into a from public.shop_auth where shop_id = sh.id;
  select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'kind', v.kind, 'value', v.value, 'label', v.label, 'exp', v.exp, 'status', v.status, 'ts', v.ts,
                                               'auto', coalesce((v.data ->> 'auto')::boolean, false), 'orderNo', v.data ->> 'orderNo') order by v.ts desc), '[]'::jsonb)
    into v_vs from (select * from public.vouchers where shop_id = sh.id order by ts desc limit 30) v;
  return jsonb_build_object('club', public.club_status(sh), 'vouchers', v_vs, 'pin', coalesce(a.pin_hash is not null, false),
    'sessions', (select count(*) from public.shop_sessions where shop_id = sh.id and exp > (extract(epoch from now()) * 1000)::bigint),
    'cadence', public.shop_cadence(sh.id));
end $$;

-- p_pin فارغ = حذف الرقم السري وإنهاء الجلسات (يُنشئ المحل رقمًا جديدًا)؛ وإلا يضبطه المالك بنفسه
create or replace function public.o_set_shop_pin(p_shop text, p_pin text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_pin text := public.norm_digits(p_pin); v_salt text;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  if not exists (select 1 from public.shops where id = p_shop and not deleted) then raise exception 'no_such_shop'; end if;
  delete from public.shop_sessions where shop_id = p_shop;
  if coalesce(btrim(p_pin), '') = '' then
    delete from public.shop_auth where shop_id = p_shop;
    return jsonb_build_object('ok', true, 'pin', false);
  end if;
  if v_pin !~ '^[0-9]{4,6}$' then raise exception 'bad_pin_format'; end if;
  v_salt := replace(gen_random_uuid()::text, '-', '');
  insert into public.shop_auth (shop_id, salt, pin_hash) values (p_shop, v_salt, public.sha_hex(v_salt || ':' || p_shop || ':' || v_pin))
  on conflict (shop_id) do update set salt = excluded.salt, pin_hash = excluded.pin_hash, fails = 0, locked_until = 0, updated_at = clock_timestamp();
  return jsonb_build_object('ok', true, 'pin', true);
end $$;

create or replace function public.o_grant_voucher(p_shop text, p_kind text, p_value numeric, p_label text, p_days integer default 30) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_id text := 'lm-' || replace(gen_random_uuid()::text, '-', ''); v_t bigint := (extract(epoch from now()) * 1000)::bigint;
        v_lab text := left(btrim(coalesce(p_label, '')), 80); v_val numeric;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  if not exists (select 1 from public.shops where id = p_shop and not deleted) then raise exception 'no_such_shop'; end if;
  if coalesce(p_kind, '') not in ('pct', 'gift') then raise exception 'bad_kind'; end if;
  v_val := case when p_kind = 'pct' then least(greatest(coalesce(p_value, 0), 0), 50) else 0 end;
  if p_kind = 'pct' and v_val <= 0 then raise exception 'bad_value'; end if;
  if v_lab = '' then
    if p_kind = 'gift' then raise exception 'label_required'; end if;
    v_lab := 'خصم ' || v_val || '% على طلبك القادم';
  end if;
  insert into public.vouchers (id, shop_id, ts, exp, kind, value, label, data)
  values (v_id, p_shop, v_t, v_t + least(greatest(coalesce(p_days, 30), 1), 180)::bigint * 86400000, p_kind, v_val, v_lab, jsonb_build_object('auto', false));
  return jsonb_build_object('ok', true, 'id', v_id);
end $$;

create or replace function public.o_void_voucher(p_id text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v public.vouchers;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  select * into v from public.vouchers where id = p_id for update;
  if not found then raise exception 'no_such_voucher'; end if;
  if v.status = 'reserved' then raise exception 'voucher_reserved'; end if;
  if v.status = 'active' then update public.vouchers set status = 'void' where id = p_id; end if;
  return jsonb_build_object('ok', true);
end $$;

-- حلّ ملاحظة محل على وصل
create or replace function public.o_ack_resolve(p_sale text, p_reply text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_t bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  perform 1 from public.sales where id = p_sale and data -> 'shopAck' ->> 'kind' = 'issue' for update;
  if not found then raise exception 'no_such_issue'; end if;
  update public.sales set data = jsonb_set(data, '{shopAck}', (data -> 'shopAck') || jsonb_build_object('resolved', true, 'resolvedAt', v_t, 'reply', left(btrim(coalesce(p_reply, '')), 200))) where id = p_sale;
  return jsonb_build_object('ok', true);
end $$;

-- محلات حان وقت تذكيرها (وتيرة شرائها تقتضي طلبًا الآن)، الأكثر تأخرًا أولًا
create or replace function public.o_due_shops() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_t bigint := (extract(epoch from now()) * 1000)::bigint;
  today date := public.alg_day((extract(epoch from now()) * 1000)::bigint)::date;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('shopId', a.shop_id, 'n', a.n, 'gap', round(a.med::numeric, 1), 'since', today - a.last_day, 'last', a.last_day)
                     order by (today - a.last_day) / nullif(a.med, 0) desc)
      from (
        select g.shop_id, count(*) as n, max(g.day::date) as last_day,
               percentile_cont(0.5) within group (order by g.gap) filter (where g.gap is not null) as med
          from (select d.shop_id, d.day, d.day::date - lag(d.day::date) over (partition by d.shop_id order by d.day) as gap
                  from (select distinct s.shop_id, public.alg_day(s.ts) as day
                          from public.sales s join public.shops sh on sh.id = s.shop_id and not sh.deleted
                         where not s.deleted and s.total > 0 and s.ts > v_t - 150::bigint * 86400000) d) g
         group by g.shop_id) a
     where a.n >= 3 and a.med is not null and (today - a.last_day) >= greatest(round(a.med * 0.8), 2)
  ), '[]'::jsonb);
end $$;

-- ---------- الصلاحيات ----------
revoke all on function public.sha_hex(text) from public, anon, authenticated;
revoke all on function public.norm_digits(text) from public, anon, authenticated;
revoke all on function public.shop_phone4(public.shops) from public, anon, authenticated;
revoke all on function public.shop_new_session(text) from public, anon, authenticated;
revoke all on function public.shop_by_token(text) from public, anon, authenticated;
revoke all on function public.club_cfg() from public, anon, authenticated;
revoke all on function public.club_month_start() from public, anon, authenticated;
revoke all on function public.club_status(public.shops) from public, anon, authenticated;
revoke all on function public.loyalty_sync(text) from public, anon, authenticated;
revoke all on function public.shop_cadence(text) from public, anon, authenticated;
revoke all on function public.apply_voucher(jsonb, jsonb) from public, anon, authenticated;
revoke all on function public.resolve_voucher(public.shops, text, text, boolean) from public, anon, authenticated;
revoke all on function public.sales_club_ai() from public, anon, authenticated;
revoke all on function public.orders_club_au() from public, anon, authenticated;
revoke all on function public.s_acct_state(text) from public, anon, authenticated;
revoke all on function public.s_set_pin(text, text, text) from public, anon, authenticated;
revoke all on function public.s_login(text, text) from public, anon, authenticated;
revoke all on function public.s_logout(text) from public, anon, authenticated;
revoke all on function public.s_account(text) from public, anon, authenticated;
revoke all on function public.s_confirm_bon(text, text, text, text) from public, anon, authenticated;
revoke all on function public.s_quote(text, jsonb, jsonb, text, text) from public, anon, authenticated;
revoke all on function public.s_order(text, jsonb, jsonb, text, text, text, text) from public, anon, authenticated;
revoke all on function public.o_set_order(text, jsonb, jsonb) from public, anon, authenticated;
revoke all on function public.o_shop_club(text) from public, anon, authenticated;
revoke all on function public.o_set_shop_pin(text, text) from public, anon, authenticated;
revoke all on function public.o_grant_voucher(text, text, numeric, text, integer) from public, anon, authenticated;
revoke all on function public.o_void_voucher(text) from public, anon, authenticated;
revoke all on function public.o_ack_resolve(text, text) from public, anon, authenticated;
revoke all on function public.o_due_shops() from public, anon, authenticated;
grant execute on function public.s_acct_state(text) to anon, authenticated;
grant execute on function public.s_set_pin(text, text, text) to anon, authenticated;
grant execute on function public.s_login(text, text) to anon, authenticated;
grant execute on function public.s_logout(text) to anon, authenticated;
grant execute on function public.s_account(text) to anon, authenticated;
grant execute on function public.s_confirm_bon(text, text, text, text) to anon, authenticated;
grant execute on function public.s_quote(text, jsonb, jsonb, text, text) to anon, authenticated;
grant execute on function public.s_order(text, jsonb, jsonb, text, text, text, text) to anon, authenticated;
grant execute on function public.o_set_order(text, jsonb, jsonb) to authenticated;
grant execute on function public.o_shop_club(text) to authenticated;
grant execute on function public.o_set_shop_pin(text, text) to authenticated;
grant execute on function public.o_grant_voucher(text, text, numeric, text, integer) to authenticated;
grant execute on function public.o_void_voucher(text) to authenticated;
grant execute on function public.o_ack_resolve(text, text) to authenticated;
grant execute on function public.o_due_shops() to authenticated;
