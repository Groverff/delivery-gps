-- ترحيل 003: دالة أرصدة العملاء لتطبيق المالك الأصلي (للمالك فقط).
-- شغّله مرة واحدة في Supabase ◂ SQL Editor (آمن لو أعدت تشغيله). لا يغيّر بيانات.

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

revoke all on function public.o_balances() from public, anon, authenticated;
grant execute on function public.o_balances() to authenticated;
