-- =====================================================================
--  مركز القيادة — قاعدة البيانات السحابية (Supabase / PostgreSQL)
--  شغّل هذا الملف كاملًا مرة واحدة في: Supabase ▸ SQL Editor ▸ New query ▸ Run
--  آمن لإعادة التشغيل (لا يحذف بياناتك).
--
--  مبدأ الأمان:
--   • المالك (حساب بريد + كلمة سر) يملك صلاحية كاملة عبر RLS.
--   • العامل يدخل برمز يعطيه له المالك (جلسة مجهولة) ولا يستطيع قراءة أي جدول مباشرة؛
--     كل ما يراه يأتيه عبر دوال w_* التي تُرجع بياناته هو فقط
--     (محلات منطقته، منتجاته بلا سعر التكلفة، مخزون سيارته، مبيعاته).
-- =====================================================================

-- ---------- أدوات ----------
-- رمز عشوائي من 10 خانات (بلا حروف ملتبسة) من بايتات UUID العشوائية
create or replace function public.new_code() returns text
language plpgsql volatile as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  b bytea := decode(replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''), 'hex');
  idx constant int[] := array[0,1,2,3,4,5,7,9,10,11];
  s text := '';
  i int;
begin
  for i in 1..10 loop
    s := s || substr(alphabet, (get_byte(b, idx[i]) & 31) + 1, 1);
  end loop;
  return s;
end $$;

create or replace function public.touch() returns trigger
language plpgsql as $$
begin new.updated_at := clock_timestamp(); return new; end $$;

-- ---------- الجداول ----------
create table if not exists public.owners (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.settings (
  k text primary key,
  v jsonb not null default '{}',
  updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.workers (
  id text primary key,
  data jsonb not null default '{}',
  code text unique default public.new_code(),
  user_id uuid,
  claimed_at timestamptz,
  deleted boolean not null default false,
  updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.products (
  id text primary key,
  data jsonb not null default '{}',
  deleted boolean not null default false,
  updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.shops (
  id text primary key,
  data jsonb not null default '{}',
  wilaya smallint,
  commune text,
  worker_id text,               -- العامل الذي أضاف المحل أو خُصّص له
  deleted boolean not null default false,
  updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.moves (
  id text primary key,
  ts bigint not null,
  worker_id text,
  type text,
  pid text,
  qty numeric,
  data jsonb not null default '{}',
  deleted boolean not null default false,
  updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.sales (
  id text primary key,
  ts bigint not null,
  worker_id text,
  shop_id text,
  total numeric not null default 0,
  paid numeric not null default 0,
  data jsonb not null default '{}',
  deleted boolean not null default false,
  updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.payments (
  id text primary key,
  ts bigint not null,
  worker_id text,
  shop_id text,
  amount numeric not null default 0,
  data jsonb not null default '{}',
  deleted boolean not null default false,
  updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.tasks (
  day text not null,
  worker_id text not null,
  data jsonb not null default '[]',
  updated_at timestamptz not null default clock_timestamp(),
  primary key (day, worker_id)
);

create table if not exists public.live (
  worker_id text primary key,
  ts bigint not null default 0,
  data jsonb not null default '{}',
  updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.tracks (
  worker_id text not null,
  day text not null,
  pts jsonb not null default '[]',
  updated_at timestamptz not null default clock_timestamp(),
  primary key (worker_id, day)
);

create table if not exists public.shifts (
  id uuid primary key default gen_random_uuid(),
  worker_id text not null,
  start_ts bigint not null,
  end_ts bigint,
  updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.claim_fail (
  user_id uuid not null,
  at timestamptz not null default now()
);

create index if not exists sales_worker_ts on public.sales (worker_id, ts);
create index if not exists sales_shop on public.sales (shop_id);
create index if not exists pay_shop on public.payments (shop_id);
create index if not exists moves_worker on public.moves (worker_id);
create index if not exists shops_commune on public.shops (commune);
create index if not exists shops_worker on public.shops (worker_id);
create index if not exists claim_fail_user on public.claim_fail (user_id, at);

do $$
declare t text;
begin
  foreach t in array array['settings','workers','products','shops','moves','sales','payments','tasks','live','tracks','shifts'] loop
    execute format('create index if not exists %I on public.%I (updated_at)', t || '_upd', t);
    execute format('drop trigger if exists %I on public.%I', t || '_touch', t);
    execute format('create trigger %I before insert or update on public.%I for each row execute function public.touch()', t || '_touch', t);
  end loop;
end $$;

-- ---------- من هو المالك؟ ----------
create or replace function public.is_owner() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.owners where user_id = auth.uid());
$$;

-- ---------- RLS: المالك فقط يصل للجداول مباشرة ----------
do $$
declare t text;
begin
  foreach t in array array['owners','settings','workers','products','shops','moves','sales','payments','tasks','live','tracks','shifts','claim_fail'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_owner', t);
    if t = 'owners' or t = 'claim_fail' then
      -- يقرأ المالك صفّه فقط؛ لا كتابة مباشرة (تتم عبر claim_owner)
      if t = 'owners' then
        execute format('create policy %I on public.%I for select using (user_id = auth.uid())', t || '_owner', t);
      end if;
    else
      execute format('create policy %I on public.%I for all using (public.is_owner()) with check (public.is_owner())', t || '_owner', t);
    end if;
  end loop;
end $$;

revoke all on all tables in schema public from anon;
revoke all on public.claim_fail from authenticated;
revoke insert, update, delete on public.owners from authenticated;

-- ---------- المالك: أول حساب يصبح المالك ----------
create or replace function public.claim_owner() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then raise exception 'owner_needs_email_account'; end if;
  if exists (select 1 from public.owners where user_id = auth.uid()) then return jsonb_build_object('owner', true, 'new', false); end if;
  if exists (select 1 from public.owners) then raise exception 'owner_exists'; end if;
  insert into public.owners (user_id) values (auth.uid());
  return jsonb_build_object('owner', true, 'new', true);
end $$;

create or replace function public.rotate_worker_code(p_id text) returns text
language plpgsql security definer set search_path = public as $$
declare c text := public.new_code();
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  update public.workers set code = c, user_id = null, claimed_at = null where id = p_id;
  if not found then raise exception 'no_such_worker'; end if;
  return c;
end $$;

-- ---------- العامل: ربط الجهاز بالرمز ----------
create or replace function public.claim_worker(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare w public.workers; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  -- ملاحظة: الأخطاء هنا تُرجَع كقيمة (لا استثناء) كي يُحفظ سجل المحاولات الفاشلة
  if (select count(*) from public.claim_fail where user_id = auth.uid() and at > now() - interval '10 minutes') >= 8 then
    return jsonb_build_object('ok', false, 'error', 'too_many_attempts');
  end if;
  select * into w from public.workers where code = c and not deleted;
  if not found then
    insert into public.claim_fail (user_id) values (auth.uid());
    perform pg_sleep(0.4);
    return jsonb_build_object('ok', false, 'error', 'invalid_code');
  end if;
  update public.workers set user_id = auth.uid(), claimed_at = now() where id = w.id;
  return jsonb_build_object('ok', true, 'worker_id', w.id, 'name', w.data ->> 'name');
end $$;

-- ---------- العامل: دوال مساعدة داخلية ----------
create or replace function public.cur_worker() returns public.workers
language plpgsql stable security definer set search_path = public as $$
declare w public.workers;
begin
  select * into w from public.workers
   where user_id = auth.uid() and not deleted and coalesce((data ->> 'active')::boolean, true);
  if not found then raise exception 'not_a_worker'; end if;
  return w;
end $$;

create or replace function public.alg_day(p_ms bigint) returns text
language sql immutable as $$
  select to_char(to_timestamp(p_ms / 1000.0) at time zone 'Africa/Algiers', 'YYYY-MM-DD');
$$;

create or replace function public.van_of(p_worker text) returns jsonb
language sql stable security definer set search_path = public as $$
  with m as (
    select pid, sum(case when type = 'load' then qty when type = 'return' then -qty else 0 end) q
      from public.moves where worker_id = p_worker and not deleted and pid is not null group by pid
  ), s as (
    select l ->> 'pid' pid, sum((l ->> 'qty')::numeric) q
      from public.sales x, jsonb_array_elements(x.data -> 'lines') l
     where x.worker_id = p_worker and not x.deleted group by 1
  ), t as (
    select coalesce(m.pid, s.pid) pid, coalesce(m.q, 0) - coalesce(s.q, 0) q from m full join s on m.pid = s.pid
  )
  select coalesce(jsonb_object_agg(pid, q) filter (where q <> 0), '{}'::jsonb) from t;
$$;

create or replace function public.strip_cost(p_sale jsonb) returns jsonb
language sql immutable as $$
  select jsonb_set(p_sale, '{lines}', coalesce((select jsonb_agg(l - 'cost') from jsonb_array_elements(p_sale -> 'lines') l), '[]'::jsonb));
$$;

-- ---------- العامل: لقطة بياناته كاملة ----------
create or replace function public.w_bootstrap() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  w public.workers := public.cur_worker();
  today text := public.alg_day((extract(epoch from now()) * 1000)::bigint);
  comm text[] := coalesce(array(select jsonb_array_elements_text(w.data -> 'communes')), '{}');
  prods text[] := coalesce(array(select jsonb_array_elements_text(w.data -> 'products')), '{}');
  van jsonb := public.van_of(w.id);
  vis text[];
  shops_j jsonb; prods_j jsonb; bal jsonb; sales_j jsonb; pays_j jsonb; tasks_j jsonb; st jsonb; offers_j jsonb;
  now_ms bigint := (extract(epoch from now()) * 1000)::bigint;
  since bigint := (extract(epoch from now()) * 1000)::bigint - 45::bigint * 86400000;
begin
  select coalesce(array_agg(s.id), '{}') into vis from public.shops s
   where not s.deleted and coalesce(s.data ->> 'pending', '') <> 'true' and (
     s.worker_id = w.id
     or (cardinality(comm) > 0 and s.commune = any (comm))
     or s.id in (select e ->> 'shopId' from public.tasks t, jsonb_array_elements(t.data) e where t.worker_id = w.id and t.day = today)
   );

  -- المول ومحلاته يظهران معًا: إن ظهر المحل يظهر مولُه، وإن ظهر المول تظهر محلاته
  vis := coalesce((select array_agg(distinct q.x) from (
      select unnest(vis) as x
      union select c.id from public.shops c where not c.deleted and c.data ->> 'parentId' = any (vis)
      union select pr.id from public.shops pr where not pr.deleted
              and pr.id in (select c2.data ->> 'parentId' from public.shops c2 where c2.id = any (vis))
    ) q where q.x is not null), '{}');

  select coalesce(jsonb_agg((s.data - 'opening' - 'demo') || jsonb_build_object('id', s.id, 'commune', s.commune, 'mine', coalesce(s.worker_id = w.id, false)) order by s.data ->> 'name'), '[]')
    into shops_j from public.shops s where s.id = any (vis);

  select coalesce(jsonb_agg((p.data - 'cost' - 'stock' - 'min' - 'demo') || jsonb_build_object('id', p.id) order by p.data ->> 'name'), '[]')
    into prods_j from public.products p
   where not p.deleted and (cardinality(prods) = 0 or p.id = any (prods) or coalesce((van ->> p.id)::numeric, 0) > 0);

  select coalesce(jsonb_object_agg(s.id, round(
      coalesce((s.data ->> 'opening')::numeric, 0)
      + coalesce((select sum(total - paid) from public.sales where shop_id = s.id and not deleted), 0)
      - coalesce((select sum(amount) from public.payments where shop_id = s.id and not deleted), 0), 2)), '{}')
    into bal from public.shops s where s.id = any (vis);

  select coalesce(jsonb_agg(public.strip_cost(x.data || jsonb_build_object('id', x.id, 'ts', x.ts, 'workerId', x.worker_id, 'shopId', x.shop_id, 'total', x.total, 'paid', x.paid)) order by x.ts desc), '[]')
    into sales_j from public.sales x where x.worker_id = w.id and not x.deleted and x.ts > since;

  select coalesce(jsonb_agg(x.data || jsonb_build_object('id', x.id, 'ts', x.ts, 'workerId', x.worker_id, 'shopId', x.shop_id, 'amount', x.amount) order by x.ts desc), '[]')
    into pays_j from public.payments x where x.worker_id = w.id and not x.deleted and x.ts > since;

  select coalesce(t.data, '[]') into tasks_j from public.tasks t where t.worker_id = w.id and t.day = today;
  select coalesce(v, '{}') into st from public.settings where k = 'shared';

  -- العروض غير المنتهية (يفلتر العامل الوقت بنفسه لأنه قد يعمل دون إنترنت)
  select coalesce(jsonb_agg(o.data || jsonb_build_object('id', o.id) order by o.updated_at), '[]'::jsonb) into offers_j
    from public.offers o
   where not o.deleted and coalesce((o.data ->> 'active')::boolean, true)
     and coalesce(nullif(o.data ->> 'to', '')::bigint, 9223372036854775807) >= now_ms;

  return jsonb_build_object(
    'server_ms', (extract(epoch from now()) * 1000)::bigint,
    'today', today,
    'worker', (w.data - 'demo') || jsonb_build_object('id', w.id),
    'settings', jsonb_build_object(
      'currency', coalesce(st ->> 'currency', 'دج'),
      'business', coalesce(st -> 'business', '{}'::jsonb),
      'workerPriceEdit', coalesce((st ->> 'workerPriceEdit')::boolean, true),
      'workerDelete', coalesce((st ->> 'workerDelete')::boolean, true)
    ),
    'products', prods_j,
    'shops', shops_j,
    'balances', bal,
    'van', van,
    'tasks', coalesce(tasks_j, '[]'::jsonb),
    'offers', offers_j,
    'best', public.best_sellers(6),
    'sales', sales_j,
    'payments', pays_j
  );
end $$;

-- ---------- العامل: رفع المبيعات (idempotent) ----------
create or replace function public.w_push_sales(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  w public.workers := public.cur_worker();
  e jsonb; l jsonb; sh public.shops; pr public.products;
  lines jsonb; total numeric; paid numeric; list_p numeric; cost_p numeric; qty numeric; price numeric;
  sid text; ts_ms bigint; now_ms bigint := (extract(epoch from now()) * 1000)::bigint; v_cnt integer;
  ok jsonb := '[]'; bad jsonb := '[]';
begin
  if jsonb_typeof(p) <> 'array' then raise exception 'bad_payload'; end if;
  if jsonb_array_length(p) > 200 then raise exception 'too_many'; end if;
  for e in select * from jsonb_array_elements(p) loop
    sid := e ->> 'id';
    if sid is null or length(sid) > 64 then continue; end if;
    select * into sh from public.shops where id = e ->> 'shopId' and not deleted;
    if not found then bad := bad || to_jsonb(sid); continue; end if;
    lines := '[]'; total := 0;
    for l in select * from jsonb_array_elements(coalesce(e -> 'lines', '[]'::jsonb)) loop
      qty := coalesce((l ->> 'qty')::numeric, 0);
      price := coalesce((l ->> 'price')::numeric, -1);
      if qty <= 0 or price < 0 then continue; end if;
      select * into pr from public.products where id = l ->> 'pid' and not deleted;
      if not found then continue; end if;
      list_p := coalesce(nullif(sh.data -> 'priceOverrides' ->> pr.id, '')::numeric, (pr.data ->> 'price')::numeric, 0);
      cost_p := coalesce((pr.data ->> 'cost')::numeric, 0);
      lines := lines || jsonb_build_array(jsonb_build_object(
        'pid', pr.id, 'qty', qty, 'price', price, 'list', list_p, 'cost', cost_p,
        'company', coalesce(pr.data ->> 'company', ''), 'name', pr.data ->> 'name'));
      total := total + qty * price;
    end loop;
    if jsonb_array_length(lines) = 0 then bad := bad || to_jsonb(sid); continue; end if;
    total := round(total, 2);
    paid := least(greatest(coalesce((e ->> 'paid')::numeric, total), 0), total);
    ts_ms := least(coalesce((e ->> 'ts')::bigint, now_ms), now_ms + 3600000);
    insert into public.sales (id, ts, worker_id, shop_id, total, paid, data)
    values (sid, ts_ms, w.id, sh.id, total, paid, jsonb_build_object(
      'id', sid, 'ts', ts_ms, 'workerId', w.id, 'shopId', sh.id, 'commune', coalesce(sh.commune, ''),
      'lines', lines, 'total', total, 'paid', paid,
      'lat', e -> 'lat', 'lng', e -> 'lng', 'note', coalesce(e ->> 'note', ''), 'receiptNo', coalesce(e ->> 'receiptNo', ''),
      'balBefore', e -> 'balBefore', 'orderId', nullif(e ->> 'orderId', '')))
    on conflict (id) do nothing;
    get diagnostics v_cnt = row_count;
    -- بيع مرتبط بطلب عن بُعد: يصير الطلب «سُلِّم»
    if v_cnt > 0 and coalesce(e ->> 'orderId', '') <> '' then
      update public.orders set status = 'delivered', data = data || jsonb_build_object('saleId', sid, 'deliveredAt', ts_ms, 'deliveredBy', w.id)
       where id = e ->> 'orderId' and status = 'accepted' and shop_id = sh.id;
    end if;
    ok := ok || to_jsonb(sid);   -- المكرر يُعدّ مقبولًا حتى لا يُعاد رفعه
  end loop;
  return jsonb_build_object('ok', ok, 'bad', bad);
end $$;

-- ---------- العامل: رفع التحصيلات ----------
create or replace function public.w_push_payments(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  w public.workers := public.cur_worker();
  e jsonb; sh public.shops; pid text; amt numeric; ts_ms bigint; now_ms bigint := (extract(epoch from now()) * 1000)::bigint;
  ok jsonb := '[]'; bad jsonb := '[]';
begin
  if jsonb_typeof(p) <> 'array' then raise exception 'bad_payload'; end if;
  if jsonb_array_length(p) > 200 then raise exception 'too_many'; end if;
  for e in select * from jsonb_array_elements(p) loop
    pid := e ->> 'id'; amt := coalesce((e ->> 'amount')::numeric, 0);
    if pid is null or length(pid) > 64 or amt <= 0 then continue; end if;
    select * into sh from public.shops where id = e ->> 'shopId' and not deleted;
    if not found then bad := bad || to_jsonb(pid); continue; end if;
    ts_ms := least(coalesce((e ->> 'ts')::bigint, now_ms), now_ms + 3600000);
    insert into public.payments (id, ts, worker_id, shop_id, amount, data)
    values (pid, ts_ms, w.id, sh.id, round(amt, 2), jsonb_build_object(
      'id', pid, 'ts', ts_ms, 'workerId', w.id, 'shopId', sh.id, 'amount', round(amt, 2),
      'lat', e -> 'lat', 'lng', e -> 'lng', 'note', coalesce(e ->> 'note', ''), 'receiptNo', coalesce(e ->> 'receiptNo', ''),
      'balBefore', e -> 'balBefore'))
    on conflict (id) do nothing;
    ok := ok || to_jsonb(pid);
  end loop;
  return jsonb_build_object('ok', ok, 'bad', bad);
end $$;

-- ---------- العامل: رفع المواقع ----------
-- كل عنصر: {ts, lat, lng, speed (م/ث), heading, acc, state}
create or replace function public.w_push_fixes(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  w public.workers := public.cur_worker();
  e jsonb; d text; newest jsonb := null; newest_ts bigint := -1; cnt int := 0;
  now_ms bigint := (extract(epoch from now()) * 1000)::bigint;
  ts_ms bigint; days jsonb := '{}'; pt jsonb;
begin
  if jsonb_typeof(p) <> 'array' then raise exception 'bad_payload'; end if;
  if jsonb_array_length(p) > 500 then raise exception 'too_many'; end if;
  for e in select * from jsonb_array_elements(p) order by (value ->> 'ts')::bigint loop
    ts_ms := coalesce((e ->> 'ts')::bigint, 0);
    if ts_ms <= 0 or ts_ms > now_ms + 600000 or (e ->> 'lat') is null or (e ->> 'lng') is null then continue; end if;
    d := public.alg_day(ts_ms);
    pt := jsonb_build_array((ts_ms / 1000), round((e ->> 'lat')::numeric, 5), round((e ->> 'lng')::numeric, 5),
                            round(coalesce((e ->> 'speed')::numeric, 0) * 3.6), round(coalesce((e ->> 'acc')::numeric, 8)));
    days := jsonb_set(days, array[d], coalesce(days -> d, '[]'::jsonb) || jsonb_build_array(pt));
    if ts_ms >= newest_ts then
      newest_ts := ts_ms;
      newest := jsonb_build_object('ts', ts_ms, 'lat', (e ->> 'lat')::numeric, 'lng', (e ->> 'lng')::numeric,
        'speed', coalesce((e ->> 'speed')::numeric, 0), 'heading', e -> 'heading', 'acc', coalesce((e ->> 'acc')::numeric, 8),
        'state', coalesce(e ->> 'state', ''));
    end if;
    cnt := cnt + 1;
  end loop;
  for d in select jsonb_object_keys(days) loop
    insert into public.tracks as tr (worker_id, day, pts) values (w.id, d, days -> d)
    on conflict (worker_id, day) do update set pts = (
      select jsonb_agg(v order by t) from (
        select distinct on ((x ->> 0)::bigint) x as v, (x ->> 0)::bigint as t
          from jsonb_array_elements(tr.pts || excluded.pts) x
         order by (x ->> 0)::bigint
      ) q);
  end loop;
  if newest is not null then
    insert into public.live as lv (worker_id, ts, data) values (w.id, newest_ts, newest)
    on conflict (worker_id) do update set ts = excluded.ts, data = excluded.data where lv.ts <= excluded.ts;
  end if;
  return jsonb_build_object('n', cnt);
end $$;

-- ---------- المالك: مسارات يوم (نقاط أحدث من آخر نقطة يملكها فقط) ----------
-- p_since = {"workerId": آخر ثانية مستلمة}. يرجع {"workerId": [[t,lat,lng,kmh,acc],...]}
create or replace function public.o_tracks(p_day text, p_since jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  return coalesce((
    select jsonb_object_agg(t.worker_id, (
      select coalesce(jsonb_agg(x order by (x ->> 0)::bigint), '[]'::jsonb)
        from jsonb_array_elements(t.pts) x
       where (x ->> 0)::bigint > coalesce((p_since ->> t.worker_id)::bigint, 0)))
      from public.tracks t where t.day = p_day), '{}'::jsonb);
end $$;

-- ---------- العامل: حالة مهمة / بدء وإنهاء الدوام / إضافة محل ----------
-- ---------- المالك: أرصدة كل العملاء (رصيد افتتاحي + مبيعات − مدفوعات) ----------
create or replace function public.o_balances() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  return coalesce((select jsonb_object_agg(s.id, round(
      coalesce((s.data ->> 'opening')::numeric, 0)
      + coalesce((select sum(x.total - x.paid) from public.sales x where x.shop_id = s.id and not x.deleted), 0)
      - coalesce((select sum(p.amount) from public.payments p where p.shop_id = s.id and not p.deleted), 0), 2))
    from public.shops s where not s.deleted), '{}'::jsonb);
end $$;

create or replace function public.w_set_task(p_day text, p_task text, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare w public.workers := public.cur_worker();
begin
  if p_status not in ('todo', 'done', 'skipped') then raise exception 'bad_status'; end if;
  update public.tasks tk set data = (
    select coalesce(jsonb_agg(case when e ->> 'id' = p_task then e || jsonb_build_object('status', p_status) else e end), '[]'::jsonb)
      from jsonb_array_elements(tk.data) e)
   where tk.worker_id = w.id and tk.day = p_day;
end $$;

create or replace function public.w_shift(p_on boolean, p_ts bigint default null) returns void
language plpgsql security definer set search_path = public as $$
declare
  w public.workers := public.cur_worker();
  t bigint := coalesce(p_ts, (extract(epoch from now()) * 1000)::bigint);
begin
  if p_on then
    if not exists (select 1 from public.shifts where worker_id = w.id and end_ts is null) then
      insert into public.shifts (worker_id, start_ts) values (w.id, t);
    end if;
  else
    update public.shifts set end_ts = t where worker_id = w.id and end_ts is null;
  end if;
  insert into public.live as lv (worker_id, ts, data) values (w.id, t, jsonb_build_object('ts', t, 'shift', p_on))
  on conflict (worker_id) do update set data = lv.data || jsonb_build_object('shift', p_on), ts = greatest(lv.ts, t);
end $$;

create or replace function public.w_upsert_shop(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  w public.workers := public.cur_worker(); sid text := p ->> 'id';
  comm text[] := coalesce(array(select jsonb_array_elements_text(w.data -> 'communes')), '{}');
  k text := coalesce(nullif(p ->> 'kind', ''), 'shop');
  par text := nullif(p ->> 'parentId', '');
  pcom text; pwil smallint;
begin
  if sid is null or length(sid) > 64 then raise exception 'bad_id'; end if;
  if (p ->> 'lat') is null or (p ->> 'lng') is null then raise exception 'no_location'; end if;
  -- نوع المكان: shop محل/بقالة · supermarket · hyper · mall مول · wholesale جملة · pharmacy · horeca مطعم/مقهى/فندق · institution مؤسسة · other
  if k not in ('shop', 'supermarket', 'hyper', 'mall', 'wholesale', 'pharmacy', 'horeca', 'institution', 'other') then k := 'other'; end if;
  if k = 'mall' then par := null; end if;               -- المول لا يكون داخل مول
  if par is not null then
    if par = sid then raise exception 'bad_parent'; end if;
    -- الأب يجب أن يكون مولًا ظاهرًا لهذا العامل
    select s.commune, s.wilaya into pcom, pwil from public.shops s
     where s.id = par and not s.deleted and s.data ->> 'kind' = 'mall'
       and (s.worker_id = w.id or (cardinality(comm) > 0 and s.commune = any (comm)));
    if not found then raise exception 'bad_parent'; end if;
  end if;
  insert into public.shops as sp (id, data, worker_id, commune, wilaya)
  values (sid, jsonb_strip_nulls(jsonb_build_object('name', coalesce(nullif(p ->> 'name', ''), 'محل جديد'), 'owner', coalesce(p ->> 'owner', ''), 'phone', coalesce(p ->> 'phone', ''),
          'address', coalesce(p ->> 'address', ''), 'notes', coalesce(p ->> 'notes', ''), 'lat', (p ->> 'lat')::numeric, 'lng', (p ->> 'lng')::numeric,
          'priceOverrides', '{}'::jsonb, 'opening', 0, 'addedBy', w.id,
          'kind', k, 'parentId', par, 'unit', nullif(left(coalesce(p ->> 'unit', ''), 40), ''))), w.id, pcom, pwil)
  on conflict (id) do update set data = sp.data || jsonb_strip_nulls(jsonb_build_object(
          'name', coalesce(nullif(p ->> 'name', ''), sp.data ->> 'name'), 'owner', coalesce(p ->> 'owner', sp.data ->> 'owner'),
          'phone', coalesce(p ->> 'phone', sp.data ->> 'phone'), 'address', coalesce(p ->> 'address', sp.data ->> 'address'),
          'kind', case when p ? 'kind' then k end, 'parentId', par, 'unit', case when p ? 'unit' then nullif(left(p ->> 'unit', 40), '') end))
    where sp.worker_id = w.id;
  return jsonb_build_object('id', sid);
end $$;

-- ---------- المالك: تحميل بضاعة السيارة وإرجاعها (ترحيل 005) ----------
-- o_move_van عملية ذرّية: تنقص من المستودع وتزيد في السيارة (أو العكس) وتسجّل الحركة.
create or replace function public.o_vans() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  return coalesce((select jsonb_object_agg(w.id, public.van_of(w.id)) from public.workers w where not w.deleted), '{}'::jsonb);
end $$;

create or replace function public.o_move_van(p_worker text, p_pid text, p_qty numeric, p_note text default '', p_op text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  q numeric := round(coalesce(p_qty, 0), 2);
  pr public.products;
  st numeric; vn numeric;
  op text := nullif(left(coalesce(p_op, ''), 40), '');
  prev public.moves;
  typ text := case when round(coalesce(p_qty, 0), 2) > 0 then 'load' else 'return' end;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  if q = 0 or abs(q) > 1000000 then raise exception 'bad_qty'; end if;
  perform 1 from public.workers where id = p_worker and not deleted;
  if not found then raise exception 'no_such_worker'; end if;
  select * into pr from public.products where id = p_pid and not deleted for update;
  if not found then raise exception 'no_such_product'; end if;
  st := coalesce(nullif(pr.data ->> 'stock', '')::numeric, 0);
  vn := coalesce((public.van_of(p_worker) ->> p_pid)::numeric, 0);
  -- إعادة المحاولة بنفس المعرّف (انقطع الاتصال قبل وصول الرد) لا تكرّر العملية
  if op is not null then
    select * into prev from public.moves where id = op;
    if found then
      if prev.worker_id is distinct from p_worker or prev.pid is distinct from p_pid or prev.qty <> abs(q) or prev.type <> typ then raise exception 'bad_op'; end if;
      return jsonb_build_object('stock', st, 'van', vn, 'dup', true);
    end if;
  end if;
  if q > 0 and st < q then raise exception 'no_stock'; end if;
  if q < 0 and vn < -q then raise exception 'no_van_stock'; end if;
  update public.products set data = jsonb_set(data, '{stock}', to_jsonb(round(st - q, 2)), true) where id = p_pid;
  insert into public.moves (id, ts, worker_id, type, pid, qty, data)
  values (coalesce(op, 'm' || substr(md5(random()::text || clock_timestamp()::text), 1, 14)),
          (extract(epoch from clock_timestamp()) * 1000)::bigint, p_worker,
          typ, p_pid, abs(q),
          jsonb_build_object('note', left(coalesce(p_note, ''), 200)));
  return jsonb_build_object('stock', round(st - q, 2), 'van', round(vn + q, 2));
end $$;

-- ---------- ضبط كمية السيارة مباشرة (ترحيل 006) ----------
-- يكتب العامل أو المالك الكمية الموجودة فعلًا؛ تُسجَّل الفروق كحركات «جرد». بلا مستودع.
create or replace function public.van_apply(p_worker text, p_items jsonb, p_op text, p_restrict boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  it jsonb; pid text; q numeric; vn numeric; d numeric; mid text;
  op text := nullif(left(coalesce(p_op, ''), 40), '');
  van jsonb := public.van_of(p_worker);
  assigned jsonb;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 300 then raise exception 'bad_items'; end if;
  select data -> 'products' into assigned from public.workers where id = p_worker and not deleted;
  for it in select * from jsonb_array_elements(p_items) loop
    if jsonb_typeof(it) <> 'object' or coalesce(jsonb_typeof(it -> 'qty'), '') <> 'number' then raise exception 'bad_items'; end if;
    pid := it ->> 'pid';
    q := round((it ->> 'qty')::numeric, 2);
    if pid is null or q is null or q < 0 or q > 1000000 then raise exception 'bad_qty'; end if;
    perform 1 from public.products where id = pid and not deleted;
    if not found then raise exception 'no_such_product'; end if;
    vn := coalesce((van ->> pid)::numeric, 0);
    -- العامل يضبط منتجاته فقط (أو ما في سيارته أصلًا)
    if p_restrict and jsonb_typeof(assigned) = 'array' and jsonb_array_length(assigned) > 0 and not (assigned ? pid) and vn = 0 then
      raise exception 'not_allowed';
    end if;
    d := round(q - vn, 2);
    if d = 0 then continue; end if;
    mid := case when op is null then 'm' || substr(md5(random()::text || clock_timestamp()::text), 1, 14)
                else 'm' || substr(md5(op || ':' || pid), 1, 16) end;
    if op is not null and exists (select 1 from public.moves where id = mid) then continue; end if;
    insert into public.moves (id, ts, worker_id, type, pid, qty, data)
    values (mid, (extract(epoch from clock_timestamp()) * 1000)::bigint, p_worker,
            case when d > 0 then 'load' else 'return' end, pid, abs(d),
            jsonb_build_object('note', 'جرد', 'set', true));
    van := jsonb_set(van, array[pid], to_jsonb(q), true);
  end loop;
  return public.van_of(p_worker);
end $$;

create or replace function public.w_set_van(p_items jsonb, p_op text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare w public.workers := public.cur_worker();
begin
  return jsonb_build_object('van', public.van_apply(w.id, p_items, p_op, true));
end $$;

create or replace function public.o_set_van(p_worker text, p_items jsonb, p_op text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  perform 1 from public.workers where id = p_worker and not deleted;
  if not found then raise exception 'no_such_worker'; end if;
  return jsonb_build_object('van', public.van_apply(p_worker, p_items, p_op, false));
end $$;

-- ---------- العامل: حذف عملية سجّلها (بيع أو تحصيل) ----------
-- خلال 24 ساعة من وقتها، وإن لم يمنع المالك ذلك (settings.workerDelete = false).
-- حذف ناعم: يبقى الصف بعلامة deleted ويُسجَّل في data من حذفه ومتى، ليراه المالك ويستعيده.
create or replace function public.w_delete_op(p_kind text, p_id text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  w public.workers := public.cur_worker();
  now_ms bigint := (extract(epoch from now()) * 1000)::bigint;
  allowed boolean := coalesce((select (v ->> 'workerDelete')::boolean from public.settings where k = 'shared'), true);
  r record;
begin
  if p_kind is null or p_kind not in ('sale', 'pay') then raise exception 'bad_kind'; end if;
  if p_kind = 'sale' then
    select id, ts, deleted into r from public.sales where id = p_id and worker_id = w.id;
  else
    select id, ts, deleted into r from public.payments where id = p_id and worker_id = w.id;
  end if;
  if not found then raise exception 'op_not_found'; end if;
  if r.deleted then return jsonb_build_object('ok', true); end if;   -- تكرار الطلب يُعدّ ناجحًا
  if not allowed then raise exception 'delete_disabled'; end if;
  if now_ms - r.ts > 86400000 then raise exception 'too_old'; end if;
  if p_kind = 'sale' then
    update public.sales set deleted = true, data = data || jsonb_build_object('deletedBy', 'worker', 'deletedAt', now_ms) where id = p_id;
  else
    update public.payments set deleted = true, data = data || jsonb_build_object('deletedBy', 'worker', 'deletedAt', now_ms) where id = p_id;
  end if;
  return jsonb_build_object('ok', true);
end $$;

-- ---------- الفواتير الرسمية ----------
-- وصل التسليم (BL) يصدره العامل في الميدان. الفاتورة يصدرها المالك من وصولات عميل واحد (وصل أو عدة وصولات).
-- لا تغيّر الفاتورة أي مبلغ في حساب العميل؛ هي عرض رسمي لنفس المبيعات مع فصل الضريبة.
-- الأسعار المسجَّلة في التطبيق تُعدّ شاملة الضريبة (TTC): HT = TTC ÷ (1 + نسبة TVA).

create table if not exists public.counters (
  k text primary key,
  n bigint not null default 0
);

create table if not exists public.invoices (
  id text primary key,
  no text not null unique,
  shop_id text not null,
  ts bigint not null,
  due_ts bigint,
  status text not null default 'unpaid' check (status in ('unpaid', 'paid', 'void')),
  ht numeric not null default 0,
  tva numeric not null default 0,
  ttc numeric not null default 0,
  data jsonb not null default '{}',
  updated_at timestamptz not null default clock_timestamp()
);
create index if not exists invoices_shop_idx on public.invoices (shop_id, ts desc);

alter table public.counters enable row level security;
alter table public.invoices enable row level security;
drop policy if exists invoices_owner on public.invoices;
create policy invoices_owner on public.invoices for all using (public.is_owner()) with check (public.is_owner());
revoke all on public.counters from anon, authenticated;
revoke all on public.invoices from anon;

-- إصدار فاتورة من وصولات عميل. الترقيم تسلسلي لكل سنة (FA-2026-0001) ويُحجَز داخل نفس العملية.
create or replace function public.o_create_invoice(p_shop text, p_sale_ids jsonb, p_due_days integer default 0, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  st jsonb := coalesce((select v from public.settings where k = 'shared'), '{}'::jsonb);
  sh public.shops;
  def_rate numeric := coalesce(nullif(st ->> 'tvaRate', '')::numeric, 19);
  now_ms bigint := (extract(epoch from now()) * 1000)::bigint;
  yr text := to_char(now() at time zone 'Africa/Algiers', 'YYYY');
  due integer := least(greatest(coalesce(p_due_days, 0), 0), 365);
  ids text[];
  bad integer;
  seq bigint;
  inv_no text;
  inv_id text;
  lines_j jsonb;
  tva_j jsonb;
  recs jsonb;
  v_ht numeric;
  v_ttc numeric;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  select * into sh from public.shops where id = p_shop and not deleted;
  if not found then raise exception 'no_such_shop'; end if;
  if p_sale_ids is null or jsonb_typeof(p_sale_ids) <> 'array' then raise exception 'bad_payload'; end if;
  ids := array(select distinct jsonb_array_elements_text(p_sale_ids));
  if cardinality(ids) = 0 then raise exception 'no_sales'; end if;
  if cardinality(ids) > 400 then raise exception 'too_many'; end if;

  -- كلها لهذا العميل، غير محذوفة، وغير مفوترة من قبل
  select count(*) into bad from unnest(ids) i
   where not exists (select 1 from public.sales s where s.id = i and s.shop_id = p_shop and not s.deleted and not (s.data ? 'invoiceNo'));
  if bad > 0 then raise exception 'sales_not_available'; end if;

  -- دمج السطور المتشابهة (نفس المنتج ونفس السعر) ثم حساب HT/TVA/TTC لكل سطر
  with raw as (
    select l ->> 'pid' as pid, coalesce(l ->> 'name', '') as name, coalesce(l ->> 'company', '') as company,
           (l ->> 'qty')::numeric as qty, (l ->> 'price')::numeric as price
      from public.sales s, jsonb_array_elements(s.data -> 'lines') l
     where s.id = any (ids)
  ), g as (
    select r.pid, max(r.name) as name, max(r.company) as company, max(coalesce(p.data ->> 'unit', '')) as unit,
           sum(r.qty) as qty, r.price, coalesce(nullif(p.data ->> 'tva', '')::numeric, def_rate) as rate
      from raw r left join public.products p on p.id = r.pid
     group by r.pid, r.price, coalesce(nullif(p.data ->> 'tva', '')::numeric, def_rate)
  ), f as (
    select g.*, round(g.qty * g.price, 2) as ttc,
           round(round(g.qty * g.price, 2) / (1 + g.rate / 100), 2) as ht
      from g
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'pid', f.pid, 'name', f.name, 'company', f.company, 'unit', f.unit, 'qty', f.qty, 'price', f.price,
           'rate', f.rate, 'ht', f.ht, 'tva', f.ttc - f.ht, 'ttc', f.ttc) order by f.company, f.name, f.price), '[]'::jsonb)
    into lines_j from f;

  select coalesce(sum((e ->> 'ht')::numeric), 0), coalesce(sum((e ->> 'ttc')::numeric), 0) into v_ht, v_ttc
    from jsonb_array_elements(lines_j) e;

  select coalesce(jsonb_agg(jsonb_build_object('rate', q.rate, 'base', q.b, 'tva', q.v) order by q.rate), '[]'::jsonb) into tva_j
    from (select (e ->> 'rate')::numeric as rate, sum((e ->> 'ht')::numeric) as b, sum((e ->> 'ttc')::numeric - (e ->> 'ht')::numeric) as v
            from jsonb_array_elements(lines_j) e group by 1) q;

  recs := coalesce((select jsonb_agg(s.data ->> 'receiptNo' order by s.ts) from public.sales s
                     where s.id = any (ids) and coalesce(s.data ->> 'receiptNo', '') <> ''), '[]'::jsonb);

  insert into public.counters (k, n) values ('inv:' || yr, 1)
  on conflict (k) do update set n = public.counters.n + 1
  returning n into seq;
  inv_no := 'FA-' || yr || '-' || lpad(seq::text, 4, '0');
  inv_id := 'inv_' || replace(gen_random_uuid()::text, '-', '');

  insert into public.invoices (id, no, shop_id, ts, due_ts, status, ht, tva, ttc, data) values (
    inv_id, inv_no, p_shop, now_ms, case when due > 0 then now_ms + due::bigint * 86400000 else null end, 'unpaid',
    v_ht, v_ttc - v_ht, v_ttc,
    jsonb_build_object(
      'saleIds', to_jsonb(ids), 'receipts', recs, 'lines', lines_j, 'tva', tva_j,
      'note', coalesce(p_note, ''), 'currency', coalesce(st ->> 'currency', 'دج'),
      'terms', coalesce(st ->> 'invoiceTerms', ''), 'rib', coalesce(st ->> 'invoiceRib', ''),
      'seller', coalesce(st -> 'business', '{}'::jsonb),
      'buyer', jsonb_build_object(
        'id', sh.id, 'name', coalesce(sh.data ->> 'name', ''), 'owner', coalesce(sh.data ->> 'owner', ''),
        'phone', coalesce(sh.data ->> 'phone', ''), 'address', coalesce(sh.data ->> 'address', ''),
        'commune', coalesce(sh.commune, ''), 'rc', coalesce(sh.data ->> 'rc', ''), 'nif', coalesce(sh.data ->> 'nif', ''),
        'nis', coalesce(sh.data ->> 'nis', ''), 'ai', coalesce(sh.data ->> 'ai', ''))
    ));

  update public.sales set data = data || jsonb_build_object('invoiceNo', inv_no, 'invoiceId', inv_id) where id = any (ids);
  return jsonb_build_object('id', inv_id, 'no', inv_no);
end $$;

-- إلغاء فاتورة: يبقى رقمها محجوزًا (لا يُعاد استعماله) وتتحرر وصولاتها لتُفوتَر من جديد.
create or replace function public.o_void_invoice(p_id text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare inv public.invoices;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  select * into inv from public.invoices where id = p_id for update;
  if not found then raise exception 'no_such_invoice'; end if;
  if inv.status = 'void' then return jsonb_build_object('ok', true); end if;
  update public.invoices
     set status = 'void', data = data || jsonb_build_object('voidAt', (extract(epoch from now()) * 1000)::bigint), updated_at = clock_timestamp()
   where id = p_id;
  update public.sales set data = data - 'invoiceNo' - 'invoiceId' where data ->> 'invoiceId' = p_id;
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.o_create_invoice(text, jsonb, integer, text) from public, anon, authenticated;
revoke all on function public.o_void_invoice(text) from public, anon, authenticated;
grant execute on function public.o_create_invoice(text, jsonb, integer, text) to authenticated;
grant execute on function public.o_void_invoice(text) to authenticated;

-- ---------- الطلب عن بُعد (QR) والعروض (ترحيل 009) ----------
-- • لكل محل رمز سري qcode يُطبع QR يفتح صفحة الطلب. المحل غير المسجّل يسجّل نفسه فيظهر عندك «بانتظار الموافقة».
-- • كل الطلبات تصل المالك أولًا (حالة new) ثم يقبلها ويُسندها لعامل (تصير مهمة في خطة العامل) أو يرفضها.
-- • الأسعار والعروض يحسبها الخادم دائمًا (price_cart)، فلا يستطيع أحد التلاعب بسعر من الهاتف.
-- • الزائر (anon) لا يقرأ أي جدول؛ فقط دوال s_* بالرمز السري، ولا يرى سعر الشراء ولا المخزون.

create table if not exists public.counters (
  k text primary key,
  n bigint not null default 0
);
alter table public.counters enable row level security;
revoke all on public.counters from anon, authenticated;

alter table public.shops add column if not exists qcode text;
create unique index if not exists shops_qcode_uq on public.shops (qcode) where qcode is not null;

-- عروض: data = {kind: free|tier|bundle, active, from, to, ...}
--   free  : {pid, buy, free}            اشترِ buy واحصل على free مجانًا
--   tier  : {pid, minQty, price}        سعر القطعة يصير price عند شراء minQty قطعة فأكثر
--   bundle: {name, items:[{pid,qty}], price}   باقة بسعر إجمالي واحد
create table if not exists public.offers (
  id text primary key,
  data jsonb not null default '{}',
  deleted boolean not null default false,
  updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.orders (
  id text primary key,
  no text not null unique,
  shop_id text not null,
  ts bigint not null,
  status text not null default 'new' check (status in ('new', 'accepted', 'delivered', 'rejected')),
  total numeric not null default 0,
  worker_id text,
  day text,
  data jsonb not null default '{}',
  updated_at timestamptz not null default clock_timestamp()
);
create index if not exists orders_status_idx on public.orders (status, ts desc);
create index if not exists orders_shop_idx on public.orders (shop_id, ts desc);
create index if not exists offers_upd on public.offers (updated_at);
create index if not exists orders_upd on public.orders (updated_at);

drop trigger if exists offers_touch on public.offers;
create trigger offers_touch before insert or update on public.offers for each row execute function public.touch();
drop trigger if exists orders_touch on public.orders;
create trigger orders_touch before insert or update on public.orders for each row execute function public.touch();

alter table public.offers enable row level security;
alter table public.orders enable row level security;
drop policy if exists offers_owner on public.offers;
create policy offers_owner on public.offers for all using (public.is_owner()) with check (public.is_owner());
drop policy if exists orders_owner on public.orders;
create policy orders_owner on public.orders for all using (public.is_owner()) with check (public.is_owner());
revoke all on public.offers from anon;
revoke all on public.orders from anon;

-- ---------- أدوات داخلية ----------
create or replace function public.offer_live(d jsonb, t bigint) returns boolean
language sql immutable as $$
  select coalesce((d ->> 'active')::boolean, true)
     and coalesce(nullif(d ->> 'from', '')::bigint, 0) <= t
     and coalesce(nullif(d ->> 'to', '')::bigint, 9223372036854775807) >= t;
$$;

create or replace function public.list_price(sh public.shops, pr public.products) returns numeric
language sql stable as $$
  select coalesce(nullif(sh.data -> 'priceOverrides' ->> pr.id, '')::numeric, nullif(pr.data ->> 'price', '')::numeric, 0);
$$;

-- الأكثر مبيعًا آخر 30 يومًا (معرّفات المنتجات)
create or replace function public.best_sellers(p_n integer default 6) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(b.pid order by b.q desc), '[]'::jsonb) from (
    select l ->> 'pid' as pid, sum((l ->> 'qty')::numeric) as q
      from public.sales x, jsonb_array_elements(x.data -> 'lines') l
     where not x.deleted and x.ts > (extract(epoch from now()) * 1000)::bigint - 30::bigint * 86400000
       and coalesce((l ->> 'price')::numeric, 0) > 0
       and (l ->> 'pid') in (select id from public.products where not deleted)
     group by 1 order by 2 desc limit greatest(p_n, 0)
  ) b;
$$;

-- ---------- محرّك الأسعار والعروض ----------
-- p_items: [{pid, qty}] بالقطعة · p_bundles: [{id, n}] · يرجع {lines, total, listTotal, savings, count, req}
-- ترتيب التطبيق: سعر الكمية (الأدنى) ثم المجاني (أكبر عرض) لكل منتج؛ الباقة سعرها الإجمالي يوزَّع على مكوّناتها بنسبة سعر القائمة
-- بحيث يطابق مجموع سطورها سعر الباقة تمامًا (الفارق الصغير يُحمَّل على آخر سطر).
create or replace function public.price_cart(sh public.shops, p_items jsonb, p_bundles jsonb, p_web boolean default true) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_t bigint := (extract(epoch from now()) * 1000)::bigint;
  v_items jsonb := coalesce(p_items, '[]'::jsonb);
  v_bund jsonb := coalesce(p_bundles, '[]'::jsonb);
  v_lines jsonb := '[]'::jsonb; v_total numeric := 0; v_ltotal numeric := 0;
  v_ritems jsonb := '[]'::jsonb; v_rbund jsonb := '[]'::jsonb;
  r record; pr public.products; ofr public.offers;
  v_q numeric; v_lp numeric; v_pz numeric; v_tier numeric; v_fq numeric;
  v_comps jsonb; c jsonb; v_s numeric; v_tt numeric; v_acc numeric; v_n int; v_k int; v_cnt int; v_qq numeric; v_pp numeric;
begin
  if jsonb_typeof(v_items) <> 'array' or jsonb_typeof(v_bund) <> 'array' then raise exception 'bad_payload'; end if;
  if jsonb_array_length(v_items) > 150 or jsonb_array_length(v_bund) > 30 then raise exception 'too_many'; end if;

  for r in
    select e ->> 'pid' as pid, sum(least(greatest(coalesce(nullif(e ->> 'qty', '')::numeric, 0), 0), 100000)) as qty, min(x.o) as ord
      from jsonb_array_elements(v_items) with ordinality as x(e, o)
     where jsonb_typeof(e) = 'object' and coalesce(e ->> 'pid', '') <> ''
     group by 1 order by 3
  loop
    v_q := r.qty;
    if v_q <= 0 then continue; end if;
    select * into pr from public.products where id = r.pid and not deleted;
    if not found then continue; end if;
    if p_web and coalesce(pr.data ->> 'web', '') = 'false' then continue; end if;
    v_lp := public.list_price(sh, pr);
    if v_lp <= 0 then continue; end if;

    select min(nullif(o.data ->> 'price', '')::numeric) into v_tier from public.offers o
     where not o.deleted and o.data ->> 'kind' = 'tier' and o.data ->> 'pid' = pr.id and public.offer_live(o.data, v_t)
       and coalesce(nullif(o.data ->> 'minQty', '')::numeric, 0) <= v_q
       and coalesce(nullif(o.data ->> 'price', '')::numeric, -1) >= 0;
    v_pz := least(v_lp, coalesce(v_tier, v_lp));

    select coalesce(max(floor(v_q / (o.data ->> 'buy')::numeric) * (o.data ->> 'free')::numeric), 0) into v_fq from public.offers o
     where not o.deleted and o.data ->> 'kind' = 'free' and o.data ->> 'pid' = pr.id and public.offer_live(o.data, v_t)
       and coalesce(nullif(o.data ->> 'buy', '')::numeric, 0) > 0
       and coalesce(nullif(o.data ->> 'free', '')::numeric, 0) > 0;

    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'pid', pr.id, 'name', pr.data ->> 'name', 'company', coalesce(pr.data ->> 'company', ''),
      'unit', coalesce(nullif(pr.data ->> 'unit', ''), 'قطعة'), 'perBox', coalesce(nullif(pr.data ->> 'perBox', '')::numeric, 0),
      'photo', coalesce(pr.data ->> 'photo', ''), 'qty', v_q, 'price', v_pz, 'list', v_lp,
      'offer', case when v_pz < v_lp then 'tier' else '' end));
    v_total := v_total + v_q * v_pz;
    v_ltotal := v_ltotal + (v_q + v_fq) * v_lp;
    v_ritems := v_ritems || jsonb_build_array(jsonb_build_object('pid', pr.id, 'qty', v_q));
    if v_fq > 0 then
      v_lines := v_lines || jsonb_build_array(jsonb_build_object(
        'pid', pr.id, 'name', pr.data ->> 'name', 'company', coalesce(pr.data ->> 'company', ''),
        'unit', coalesce(nullif(pr.data ->> 'unit', ''), 'قطعة'), 'perBox', coalesce(nullif(pr.data ->> 'perBox', '')::numeric, 0),
        'photo', coalesce(pr.data ->> 'photo', ''), 'qty', v_fq, 'price', 0, 'list', v_lp, 'free', true, 'offer', 'free'));
    end if;
  end loop;

  for r in
    select e ->> 'id' as id, sum(least(greatest(coalesce(nullif(e ->> 'n', '')::int, 0), 0), 99)) as n, min(x.o) as ord
      from jsonb_array_elements(v_bund) with ordinality as x(e, o)
     where jsonb_typeof(e) = 'object' and coalesce(e ->> 'id', '') <> ''
     group by 1 order by 3
  loop
    v_n := least(r.n, 99);
    if v_n <= 0 then continue; end if;
    select * into ofr from public.offers where id = r.id and not deleted and data ->> 'kind' = 'bundle' and public.offer_live(data, v_t);
    if not found then raise exception 'offer_expired'; end if;
    v_comps := '[]'::jsonb; v_s := 0;
    for c in select * from jsonb_array_elements(coalesce(ofr.data -> 'items', '[]'::jsonb)) loop
      v_qq := coalesce(nullif(c ->> 'qty', '')::numeric, 0) * v_n;
      select * into pr from public.products where id = c ->> 'pid' and not deleted;
      if not found or v_qq <= 0 then raise exception 'offer_expired'; end if;
      v_lp := public.list_price(sh, pr);
      v_comps := v_comps || jsonb_build_array(jsonb_build_object(
        'pid', pr.id, 'name', pr.data ->> 'name', 'company', coalesce(pr.data ->> 'company', ''),
        'unit', coalesce(nullif(pr.data ->> 'unit', ''), 'قطعة'), 'perBox', coalesce(nullif(pr.data ->> 'perBox', '')::numeric, 0),
        'photo', coalesce(pr.data ->> 'photo', ''), 'qty', v_qq, 'list', v_lp));
      v_s := v_s + v_qq * v_lp;
    end loop;
    v_cnt := jsonb_array_length(v_comps);
    if v_cnt = 0 then raise exception 'offer_expired'; end if;
    v_tt := coalesce(nullif(ofr.data ->> 'price', '')::numeric, 0) * v_n;
    v_acc := 0;
    for v_k in 0 .. v_cnt - 1 loop
      c := v_comps -> v_k;
      v_qq := (c ->> 'qty')::numeric; v_lp := (c ->> 'list')::numeric;
      if v_s <= 0 then
        v_pp := v_lp;
      elsif v_k < v_cnt - 1 then
        v_pp := round(v_lp * v_tt / v_s, 2);
      else
        v_pp := greatest(round((v_tt - v_acc) / v_qq, 4), 0);
      end if;
      v_acc := v_acc + v_qq * v_pp;
      v_lines := v_lines || jsonb_build_array(c || jsonb_build_object('price', v_pp, 'bundle', ofr.id, 'bundleName', coalesce(nullif(ofr.data ->> 'name', ''), 'باقة'), 'offer', 'bundle'));
    end loop;
    v_total := v_total + v_acc;
    v_ltotal := v_ltotal + v_s;
    v_rbund := v_rbund || jsonb_build_array(jsonb_build_object('id', ofr.id, 'n', v_n));
  end loop;

  return jsonb_build_object('lines', v_lines, 'total', round(v_total, 2), 'listTotal', round(v_ltotal, 2),
    'savings', greatest(round(v_ltotal - v_total, 2), 0), 'count', jsonb_array_length(v_lines),
    'req', jsonb_build_object('items', v_ritems, 'bundles', v_rbund));
end $$;

-- ---------- الزائر (صفحة الطلب): بالرمز السري فقط ----------
create or replace function public.s_catalog(p_code text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  sh public.shops; v_st jsonb; v_t bigint := (extract(epoch from now()) * 1000)::bigint;
  v_prods jsonb; v_offs jsonb; v_ords jsonb; v_last jsonb;
begin
  select * into sh from public.shops where qcode = upper(btrim(coalesce(p_code, ''))) and not deleted;
  if not found then raise exception 'bad_code'; end if;
  select v into v_st from public.settings where k = 'shared';
  v_st := coalesce(v_st, '{}'::jsonb);

  select coalesce(jsonb_agg(jsonb_build_object(
      'id', p.id, 'name', p.data ->> 'name', 'company', coalesce(p.data ->> 'company', ''), 'cat', coalesce(p.data ->> 'cat', ''),
      'unit', coalesce(nullif(p.data ->> 'unit', ''), 'قطعة'), 'perBox', coalesce(nullif(p.data ->> 'perBox', '')::numeric, 0),
      'photo', coalesce(p.data ->> 'photo', ''), 'badge', coalesce(p.data ->> 'badge', ''), 'price', public.list_price(sh, p))
    order by p.data ->> 'company', p.data ->> 'name'), '[]'::jsonb)
    into v_prods from public.products p
   where not p.deleted and coalesce(p.data ->> 'web', '') <> 'false' and public.list_price(sh, p) > 0;

  select coalesce(jsonb_agg(o.data || jsonb_build_object('id', o.id) order by o.updated_at), '[]'::jsonb)
    into v_offs from public.offers o where not o.deleted and public.offer_live(o.data, v_t);

  select coalesce(jsonb_agg(jsonb_build_object('no', x.no, 'ts', x.ts, 'status', x.status, 'total', x.total) order by x.ts desc), '[]'::jsonb)
    into v_ords from (select * from public.orders where shop_id = sh.id order by ts desc limit 6) x;

  select o.data -> 'req' into v_last from public.orders o
   where o.shop_id = sh.id and o.status <> 'rejected' and o.data ? 'req' order by o.ts desc limit 1;

  return jsonb_build_object(
    'shop', jsonb_build_object('name', sh.data ->> 'name', 'owner', coalesce(sh.data ->> 'owner', ''), 'phone', coalesce(sh.data ->> 'phone', ''),
                               'address', coalesce(sh.data ->> 'address', ''), 'kind', coalesce(sh.data ->> 'kind', 'shop'),
                               'photo', coalesce(sh.data ->> 'photo', ''), 'pending', coalesce(sh.data ->> 'pending', '') = 'true'),
    'business', jsonb_build_object('name', coalesce(v_st #>> '{business,name}', ''), 'phone', coalesce(v_st #>> '{business,phone}', ''), 'address', coalesce(v_st #>> '{business,address}', '')),
    'currency', coalesce(v_st ->> 'currency', 'دج'),
    'minOrder', coalesce(nullif(v_st ->> 'orderMin', '')::numeric, 0),
    'products', v_prods, 'offers', v_offs, 'best', public.best_sellers(6),
    'orders', v_ords, 'last', coalesce(v_last, 'null'::jsonb), 'now', v_t);
end $$;

create or replace function public.s_quote(p_code text, p_items jsonb, p_bundles jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare sh public.shops; v_r jsonb; v_mo numeric;
begin
  select * into sh from public.shops where qcode = upper(btrim(coalesce(p_code, ''))) and not deleted;
  if not found then raise exception 'bad_code'; end if;
  v_r := public.price_cart(sh, p_items, p_bundles, true);
  v_mo := coalesce(nullif((select v ->> 'orderMin' from public.settings where k = 'shared'), '')::numeric, 0);
  return v_r || jsonb_build_object('minOrder', v_mo);
end $$;

-- محل جديد يسجّل نفسه (يظهر عند المالك «بانتظار الموافقة») ويحصل على رمزه فورًا ليطلب
create or replace function public.s_register(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_nm text; v_ow text; v_ph text; v_ad text; v_kind text; v_lat numeric; v_lng numeric; v_id text; v_code text;
begin
  if jsonb_typeof(p) <> 'object' then raise exception 'bad_payload'; end if;
  v_nm := btrim(coalesce(p ->> 'name', ''));
  v_ow := left(btrim(coalesce(p ->> 'owner', '')), 80);
  v_ph := regexp_replace(coalesce(p ->> 'phone', ''), '[^0-9]', '', 'g');
  v_ad := left(btrim(coalesce(p ->> 'address', '')), 200);
  v_kind := coalesce(nullif(p ->> 'kind', ''), 'shop');
  if char_length(v_nm) < 2 or char_length(v_nm) > 80 then raise exception 'bad_name'; end if;
  if char_length(v_ph) < 9 or char_length(v_ph) > 15 then raise exception 'bad_phone'; end if;
  if v_kind not in ('shop', 'supermarket', 'hyper', 'wholesale', 'pharmacy', 'horeca', 'institution', 'other') then v_kind := 'shop'; end if;
  begin
    v_lat := nullif(p ->> 'lat', '')::numeric; v_lng := nullif(p ->> 'lng', '')::numeric;
  exception when others then v_lat := null; v_lng := null;
  end;
  if v_lat is null or v_lng is null or v_lat not between 18 and 38 or v_lng not between -9 and 12 then v_lat := null; v_lng := null; end if;
  if exists (select 1 from public.shops s where not s.deleted
              and char_length(regexp_replace(coalesce(s.data ->> 'phone', ''), '[^0-9]', '', 'g')) >= 9
              and right(regexp_replace(coalesce(s.data ->> 'phone', ''), '[^0-9]', '', 'g'), 9) = right(v_ph, 9)) then
    raise exception 'phone_exists';
  end if;
  if (select count(*) from public.shops where not deleted and data ->> 'pending' = 'true') >= 60 then raise exception 'busy'; end if;
  v_id := 'q' || lower(public.new_code());
  loop
    v_code := public.new_code();
    exit when not exists (select 1 from public.shops where qcode = v_code);
  end loop;
  insert into public.shops (id, data, qcode) values (v_id, jsonb_strip_nulls(jsonb_build_object(
    'name', v_nm, 'owner', v_ow, 'phone', v_ph, 'address', v_ad, 'lat', v_lat, 'lng', v_lng, 'kind', v_kind,
    'priceOverrides', '{}'::jsonb, 'opening', 0, 'pending', true, 'source', 'qr',
    'createdAt', (extract(epoch from now()) * 1000)::bigint)), v_code);
  return jsonb_build_object('code', v_code);
end $$;

create or replace function public.s_order(p_code text, p_items jsonb, p_bundles jsonb, p_note text default '', p_req text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  sh public.shops; v_r jsonb; v_mo numeric; v_yr text; v_seq bigint; v_id text; v_no text; ex public.orders;
  v_req text := left(btrim(coalesce(p_req, '')), 64);
  v_t bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  select * into sh from public.shops where qcode = upper(btrim(coalesce(p_code, ''))) and not deleted;
  if not found then raise exception 'bad_code'; end if;
  if v_req <> '' then
    select * into ex from public.orders where shop_id = sh.id and data ->> 'req_id' = v_req;
    if found then return jsonb_build_object('id', ex.id, 'no', ex.no, 'total', ex.total, 'dup', true); end if;
  end if;
  v_r := public.price_cart(sh, p_items, p_bundles, true);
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
                                 'address', coalesce(sh.data ->> 'address', ''), 'pending', coalesce(sh.data ->> 'pending', '') = 'true')));
  return jsonb_build_object('id', v_id, 'no', v_no, 'total', (v_r ->> 'total')::numeric);
end $$;

-- ---------- المالك ----------
-- رمز QR الخاص بمحل (يُنشأ عند أول طلب؛ p_rotate = رمز جديد يُبطل القديم)
create or replace function public.o_shop_code(p_shop text, p_rotate boolean default false) returns text
language plpgsql security definer set search_path = public as $$
declare v_cur text; v_code text;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  select qcode into v_cur from public.shops where id = p_shop and not deleted for update;
  if not found then raise exception 'no_such_shop'; end if;
  if v_cur is not null and not p_rotate then return v_cur; end if;
  loop
    v_code := public.new_code();
    exit when not exists (select 1 from public.shops where qcode = v_code);
  end loop;
  update public.shops set qcode = v_code where id = p_shop;
  return v_code;
end $$;

-- تعديل كميات طلب جديد (يعاد تسعيره بالعروض الحالية)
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
  v_r := public.price_cart(sh, p_items, p_bundles, false);
  if jsonb_array_length(v_r -> 'lines') = 0 then raise exception 'empty_order'; end if;
  update public.orders set total = (v_r ->> 'total')::numeric,
    data = data || jsonb_build_object('lines', v_r -> 'lines', 'req', v_r -> 'req', 'listTotal', v_r -> 'listTotal', 'savings', v_r -> 'savings', 'edited', true)
   where id = p_id;
  return jsonb_build_object('ok', true, 'total', (v_r ->> 'total')::numeric);
end $$;

-- قبول طلب وإسناده لعامل في يوم (اليوم افتراضيًا): يصير مهمة في خطة العامل، ويُعتمد المحل الجديد
create or replace function public.o_accept_order(p_id text, p_worker text, p_day text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_o public.orders; v_day text; v_e jsonb; v_now bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  select * into v_o from public.orders where id = p_id for update;
  if not found then raise exception 'no_such_order'; end if;
  if v_o.status <> 'new' then raise exception 'order_not_new'; end if;
  if not exists (select 1 from public.workers where id = p_worker and not deleted) then raise exception 'no_such_worker'; end if;
  v_day := coalesce(nullif(p_day, ''), public.alg_day(v_now));
  if v_day !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'bad_day'; end if;
  v_e := jsonb_build_object('id', 'ord-' || v_o.id, 'shopId', v_o.shop_id, 'status', 'todo', 'note', 'طلب ' || v_o.no,
                            'orderId', v_o.id, 'orderNo', v_o.no, 'total', v_o.total, 'req', coalesce(v_o.data -> 'req', '{}'::jsonb));
  insert into public.tasks as tk (day, worker_id, data) values (v_day, p_worker, jsonb_build_array(v_e))
  on conflict (day, worker_id) do update set data = tk.data || jsonb_build_array(v_e);
  update public.orders set status = 'accepted', worker_id = p_worker, day = v_day, data = data || jsonb_build_object('acceptedAt', v_now) where id = p_id;
  update public.shops set data = data - 'pending' where id = v_o.shop_id and data ->> 'pending' = 'true';
  return jsonb_build_object('ok', true, 'day', v_day);
end $$;

create or replace function public.o_reject_order(p_id text, p_reason text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_o public.orders; v_now bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  select * into v_o from public.orders where id = p_id for update;
  if not found then raise exception 'no_such_order'; end if;
  if v_o.status not in ('new', 'accepted') then raise exception 'order_closed'; end if;
  if v_o.status = 'accepted' and v_o.worker_id is not null then
    update public.tasks tk set data = coalesce((select jsonb_agg(e) from jsonb_array_elements(tk.data) e where e ->> 'id' <> 'ord-' || v_o.id), '[]'::jsonb)
     where tk.worker_id = v_o.worker_id and tk.day = v_o.day;
  end if;
  update public.orders set status = 'rejected', data = data || jsonb_build_object('reason', left(btrim(coalesce(p_reason, '')), 300), 'rejectedAt', v_now) where id = p_id;
  return jsonb_build_object('ok', true);
end $$;

-- ---------- الصلاحيات على الدوال ----------
do $$
declare f text;
begin
  foreach f in array array[
    'new_code()', 'touch()', 'is_owner()', 'claim_owner()', 'rotate_worker_code(text)', 'claim_worker(text)',
    'cur_worker()', 'alg_day(bigint)', 'van_of(text)', 'strip_cost(jsonb)', 'w_bootstrap()', 'w_push_sales(jsonb)',
    'w_push_payments(jsonb)', 'w_push_fixes(jsonb)', 'w_set_task(text,text,text)', 'w_shift(boolean,bigint)', 'w_upsert_shop(jsonb)', 'o_tracks(text,jsonb)', 'o_balances()', 'o_vans()', 'o_move_van(text,text,numeric,text,text)', 'van_apply(text,jsonb,text,boolean)', 'w_set_van(jsonb,text)', 'o_set_van(text,jsonb,text)', 'w_delete_op(text,text)'
  ] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;

grant execute on function public.new_code() to authenticated;   -- قيمة افتراضية لعمود code
grant execute on function public.is_owner() to authenticated;
grant execute on function public.claim_owner() to authenticated;
grant execute on function public.rotate_worker_code(text) to authenticated;
grant execute on function public.o_tracks(text, jsonb) to authenticated;
grant execute on function public.o_balances() to authenticated;
grant execute on function public.o_vans() to authenticated;
grant execute on function public.o_move_van(text, text, numeric, text, text) to authenticated;
grant execute on function public.w_set_van(jsonb, text) to authenticated;
grant execute on function public.o_set_van(text, jsonb, text) to authenticated;
grant execute on function public.w_delete_op(text, text) to authenticated;
grant execute on function public.claim_worker(text) to authenticated;
grant execute on function public.w_bootstrap() to authenticated;
grant execute on function public.w_push_sales(jsonb) to authenticated;
grant execute on function public.w_push_payments(jsonb) to authenticated;
grant execute on function public.w_push_fixes(jsonb) to authenticated;
grant execute on function public.w_set_task(text, text, text) to authenticated;
grant execute on function public.w_shift(boolean, bigint) to authenticated;
grant execute on function public.w_upsert_shop(jsonb) to authenticated;

-- صلاحيات الطلب عن بُعد: الزائر (anon) يستعمل أربع دوال s_* فقط بالرمز السري؛ والمالك بقية دوال o_*.
revoke all on function public.offer_live(jsonb, bigint) from public, anon, authenticated;
revoke all on function public.list_price(public.shops, public.products) from public, anon, authenticated;
revoke all on function public.best_sellers(integer) from public, anon, authenticated;
revoke all on function public.price_cart(public.shops, jsonb, jsonb, boolean) from public, anon, authenticated;
revoke all on function public.s_catalog(text) from public, anon, authenticated;
revoke all on function public.s_quote(text, jsonb, jsonb) from public, anon, authenticated;
revoke all on function public.s_register(jsonb) from public, anon, authenticated;
revoke all on function public.s_order(text, jsonb, jsonb, text, text) from public, anon, authenticated;
revoke all on function public.o_shop_code(text, boolean) from public, anon, authenticated;
revoke all on function public.o_set_order(text, jsonb, jsonb) from public, anon, authenticated;
revoke all on function public.o_accept_order(text, text, text) from public, anon, authenticated;
revoke all on function public.o_reject_order(text, text) from public, anon, authenticated;
grant execute on function public.s_catalog(text) to anon, authenticated;
grant execute on function public.s_quote(text, jsonb, jsonb) to anon, authenticated;
grant execute on function public.s_register(jsonb) to anon, authenticated;
grant execute on function public.s_order(text, jsonb, jsonb, text, text) to anon, authenticated;
grant execute on function public.o_shop_code(text, boolean) to authenticated;
grant execute on function public.o_set_order(text, jsonb, jsonb) to authenticated;
grant execute on function public.o_accept_order(text, text, text) to authenticated;
grant execute on function public.o_reject_order(text, text) to authenticated;

-- ---------- الصور (ترحيل 004) ----------
-- القراءة: عامة بالرابط (أسماء الملفات عشوائية لا يمكن تخمينها) ليظهر المنتج للعامل وللزبون بسهولة.
-- الكتابة والحذف: المالك فقط. الحد الأقصى 2 ميغابايت، صور فقط.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = true, file_size_limit = 2097152, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

drop policy if exists photos_owner_write on storage.objects;
create policy photos_owner_write on storage.objects for all to authenticated
  using (bucket_id = 'photos' and public.is_owner())
  with check (bucket_id = 'photos' and public.is_owner());

-- ---------- بطاقة الشريك (ترحيل 010) ----------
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
