-- ترحيل 002: أنواع الأماكن (محل / سوبرماركت / مول …) والمول الذي يضم عدة محلات.
-- شغّله مرة واحدة فقط في Supabase ◂ SQL Editor (آمن لو أعدت تشغيله).
-- لا يغيّر الجداول ولا البيانات القائمة؛ يستبدل دالتين فقط. الصلاحيات الحالية تبقى كما هي.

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
      'workerPriceEdit', coalesce((st ->> 'workerPriceEdit')::boolean, true)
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
