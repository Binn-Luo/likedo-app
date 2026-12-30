-- Durable owner-scoped receipts for seller product image uploads.
create table if not exists public.seller_product_media_uploads (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  object_path text not null unique,
  upload_state text not null default 'pending'
    check (upload_state in ('pending','uploaded')),
  created_at timestamptz not null default now(),
  constraint seller_product_media_owner_path_check check (
    split_part(object_path, '/', 1) = owner_id::text
    and split_part(object_path, '/', 2) = product_id::text
    and split_part(object_path, '/', 3) <> ''
  )
);
create index if not exists seller_product_media_owner_created_idx
  on public.seller_product_media_uploads(owner_id, created_at);
create index if not exists seller_product_media_product_idx
  on public.seller_product_media_uploads(owner_id, product_id);

alter table public.seller_product_media_uploads enable row level security;
revoke all on table public.seller_product_media_uploads from anon, authenticated;
grant select, insert, delete on table public.seller_product_media_uploads to authenticated;
create policy "sellers manage own staged product media"
on public.seller_product_media_uploads for all to authenticated
using (owner_id = (select auth.uid()))
with check (
  owner_id = (select auth.uid())
  and exists (
    select 1 from public.products p
    where p.id = product_id and p.seller_id = (select auth.uid())
  )
);

drop policy if exists "sellers delete own product media" on storage.objects;
create policy "sellers delete own product media"
on storage.objects for delete to authenticated
using (
  bucket_id = 'product-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create or replace function public.mark_seller_product_media_uploaded(p_upload_id uuid)
returns void language plpgsql security definer set search_path = ''
as $function$
declare
  v_owner uuid := auth.uid();
  v_path text;
begin
  if v_owner is null then raise exception 'Authentication required'; end if;
  select object_path into v_path
  from public.seller_product_media_uploads
  where id = p_upload_id and owner_id = v_owner and upload_state = 'pending'
  for update;
  if v_path is null then raise exception 'Pending product media receipt not found'; end if;
  if not exists (select 1 from storage.objects where bucket_id = 'product-media' and name = v_path) then
    raise exception 'Product media Storage object does not exist';
  end if;
  update public.seller_product_media_uploads set upload_state = 'uploaded'
  where id = p_upload_id and owner_id = v_owner;
end;
$function$;
revoke all on function public.mark_seller_product_media_uploaded(uuid) from public, anon;
grant execute on function public.mark_seller_product_media_uploaded(uuid) to authenticated;

-- Product image URLs and receipt cleanup commit together. A timed-out response
-- cannot leave an attached image looking like an abandoned upload.
create or replace function public.attach_seller_product_media_uploads(
  p_product_id uuid,
  p_image_urls text[],
  p_cover_image_url text default null
)
returns void language plpgsql security definer set search_path = ''
as $function$
declare
  v_owner uuid := auth.uid();
  v_receipt record;
  v_public_url text;
begin
  if v_owner is null then raise exception 'Authentication required'; end if;
  if not exists (
    select 1 from public.products
    where id = p_product_id and seller_id = v_owner
    for update
  ) then raise exception 'Product not owned by current seller'; end if;

  if exists (
    select 1 from public.seller_product_media_uploads
    where owner_id = v_owner and product_id = p_product_id and upload_state = 'pending'
  ) then raise exception 'Product media upload is still pending'; end if;

  for v_receipt in
    select object_path from public.seller_product_media_uploads
    where owner_id = v_owner and product_id = p_product_id and upload_state = 'uploaded'
    for update
  loop
    if not exists (
      select 1 from storage.objects
      where bucket_id = 'product-media' and name = v_receipt.object_path
    ) then
      raise exception 'Staged product media Storage object is missing';
    end if;
    v_public_url := '/storage/v1/object/public/product-media/' || v_receipt.object_path;
    if not exists (
      select 1 from unnest(coalesce(p_image_urls, '{}'::text[]) || array[coalesce(p_cover_image_url, '')]) as item(url)
      where position('/storage/v1/object/public/product-media/' in item.url) > 0
        and right(item.url, length(v_receipt.object_path)) = v_receipt.object_path
    ) then
      raise exception 'Staged product media must be referenced by the product';
    end if;
  end loop;

  update public.products
  set image_urls = coalesce(p_image_urls, '{}'::text[]),
      cover_image_url = coalesce(p_cover_image_url, cover_image_url),
      updated_at = now()
  where id = p_product_id and seller_id = v_owner;

  delete from public.seller_product_media_uploads
  where owner_id = v_owner and product_id = p_product_id and upload_state = 'uploaded';
end;
$function$;
revoke all on function public.attach_seller_product_media_uploads(uuid,text[],text) from public, anon;
grant execute on function public.attach_seller_product_media_uploads(uuid,text[],text) to authenticated;
