-- ترحيل 005: تحميل بضاعة سيارة العامل وإرجاعها (للمالك فقط).
-- شغّله مرة واحدة في Supabase ◂ SQL Editor (آمن لو أعدت تشغيله). لا يغيّر بيانات قائمة.
--
-- o_move_van: عملية واحدة ذرّية — تنقص من المستودع وتزيد في السيارة (أو العكس عند الإرجاع) وتسجّل الحركة.
-- o_vans: ما في سيارة كل عامل الآن = المحمَّل − المُرجَع − المباع.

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

revoke all on function public.o_vans() from public, anon, authenticated;
revoke all on function public.o_move_van(text, text, numeric, text, text) from public, anon, authenticated;
grant execute on function public.o_vans() to authenticated;
grant execute on function public.o_move_van(text, text, numeric, text, text) to authenticated;
