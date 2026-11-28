-- CashRápido · fotos de recibos (Supabase Storage)
--
-- Los gastos del negocio y los movimientos personales guardan en sus datos
-- únicamente el nombre del archivo (`receiptImageFileName`). Los bytes de la
-- imagen viven en este bucket privado, en una carpeta por usuario:
--
--   receipts/<auth.uid()>/receipt_<uuid>.jpg
--
-- Las políticas comprueban la primera carpeta de la ruta contra `auth.uid()`,
-- de modo que cada cuenta solo puede leer, subir, reemplazar y borrar sus
-- propias fotos. El bucket nunca es público; la app usa el cliente autenticado
-- para descargarlas.
--
-- Ejecutar después de las migraciones de la nube. Es idempotente.

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'receipts',
  'receipts',
  false,
  5242880, -- 5 MB por imagen
  array['image/jpeg', 'image/png', 'image/webp', 'image/heic']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Lectura de las imágenes propias.
drop policy if exists "receipts_select_own" on storage.objects;
create policy "receipts_select_own"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'receipts'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
);

-- Subida inicial (también cubre el upsert de una imagen reemplazada).
drop policy if exists "receipts_insert_own" on storage.objects;
create policy "receipts_insert_own"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'receipts'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
);

-- Reemplazo de una imagen con `upsert: true`.
drop policy if exists "receipts_update_own" on storage.objects;
create policy "receipts_update_own"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'receipts'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
)
with check (
  bucket_id = 'receipts'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
);

-- Borrado de las imágenes propias.
drop policy if exists "receipts_delete_own" on storage.objects;
create policy "receipts_delete_own"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'receipts'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
);
