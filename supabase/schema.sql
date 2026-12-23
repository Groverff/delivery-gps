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
  shops_j jsonb; prods_j jsonb; bal jsonb; sales_j jsonb; pays_j jsonb; tasks_j jsonb; st jsonb;
  since bigint := (extract(epoch from now()) * 1000)::bigint - 45::bigint * 86400000;
begin
  select coalesce(array_agg(s.id), '{}') into vis from public.shops s
   where not s.deleted and (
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
  sid text; ts_ms bigint; now_ms bigint := (extract(epoch from now()) * 1000)::bigint;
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
      'balBefore', e -> 'balBefore'))
    on conflict (id) do nothing;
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
