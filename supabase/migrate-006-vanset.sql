-- ترحيل 006: ضبط الكمية في سيارة العامل مباشرة (بدون مستودع ولا تحميل ولا إرجاع).
-- شغّله مرة واحدة في Supabase ◂ SQL Editor (آمن لو أعدت تشغيله). لا يغيّر بيانات قائمة.
--
-- يكتب العامل (أو المالك) الكمية الموجودة فعلًا في السيارة لكل صنف، فتُسجَّل الفروق كحركات «جرد».
-- المبيعات تُخصم منها كما هو معتاد. معرّف العملية يمنع تكرار الضبط لو أُعيد إرسال الطلب.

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

revoke all on function public.van_apply(text, jsonb, text, boolean) from public, anon, authenticated;
revoke all on function public.w_set_van(jsonb, text) from public, anon, authenticated;
revoke all on function public.o_set_van(text, jsonb, text) from public, anon, authenticated;
grant execute on function public.w_set_van(jsonb, text) to authenticated;
grant execute on function public.o_set_van(text, jsonb, text) to authenticated;
