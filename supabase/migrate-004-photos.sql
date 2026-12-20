-- ترحيل 004: مخزن الصور (للعمال والمحلات والمولات والمنتجات).
-- شغّله مرة واحدة في Supabase ◂ SQL Editor (آمن لو أعدت تشغيله). لا يغيّر بيانات.
--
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
