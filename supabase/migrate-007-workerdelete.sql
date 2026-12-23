-- الحذف: العامل يحذف عملياته (خلال 24 ساعة) والمالك يمنع ذلك أو يسمح به من الإعدادات.
-- شغّله مرة واحدة في Supabase ◂ SQL Editor (آمن لو أعدته).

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

revoke all on function public.w_bootstrap() from public, anon, authenticated;
revoke all on function public.w_delete_op(text, text) from public, anon, authenticated;
grant execute on function public.w_bootstrap() to authenticated;
grant execute on function public.w_delete_op(text, text) to authenticated;
