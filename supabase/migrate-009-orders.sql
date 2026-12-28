-- ترحيل 009: الطلب عن بُعد بـ QR + العروض (اشترِ X واحصل على Y مجانًا، سعر الكمية، باقات، عروض بتاريخ).
-- شغّله مرة واحدة في Supabase ◂ SQL Editor (آمن لو أعدته).

-- ---------- العامل: لقطة بياناته كاملة (تضيف العروض والأكثر مبيعًا، وتُخفي المحلات بانتظار الموافقة) ----------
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

-- ---------- العامل: رفع المبيعات (يربط البيع بالطلب فيصير «سُلِّم») ----------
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
