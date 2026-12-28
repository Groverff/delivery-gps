-- ترحيل 008: الفواتير الرسمية (FA-السنة-رقم) مع فصل ضريبة TVA.
-- شغّله مرة واحدة في Supabase ◂ SQL Editor (آمن لو أعدته). لا يغيّر أي مبلغ في حسابات العملاء.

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
