create extension if not exists pgcrypto;
do $$ begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
end $$;
create schema if not exists auth;
create or replace function auth.uid() returns uuid language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
grant usage on schema auth to authenticated;
grant execute on function auth.uid() to authenticated;
create schema if not exists storage;
create table storage.objects(bucket_id text not null,name text not null,primary key(bucket_id,name));
create or replace function storage.foldername(name text) returns text[]
language sql immutable as $$ select string_to_array(name,'/') $$;
create table public.profiles(id uuid primary key);
create table public.products(
 id uuid primary key, seller_id uuid not null references public.profiles(id),
 image_urls text[] not null default '{}', cover_image_url text, updated_at timestamptz not null default now()
);
alter table public.products enable row level security;
grant select,update on public.products to authenticated;
create policy "seller reads own products" on public.products for select to authenticated using(seller_id=(select auth.uid()));
create policy "seller updates own products" on public.products for update to authenticated using(seller_id=(select auth.uid())) with check(seller_id=(select auth.uid()));
insert into public.profiles values
 ('00000000-0000-0000-0000-000000000001'),
 ('00000000-0000-0000-0000-000000000002');
insert into public.products(id,seller_id) values
 ('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001'),
 ('10000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000002');

-- Simulates the trusted Storage service writing an object. Test clients never
-- receive direct INSERT privileges on storage.objects.
create or replace function public.test_put_product_media_object(p_path text)
returns void language sql security definer set search_path = ''
as $$ insert into storage.objects(bucket_id,name) values('product-media',p_path) $$;
grant execute on function public.test_put_product_media_object(text) to authenticated;

create or replace function public.test_delete_product_media_object(p_path text)
returns void language sql security definer set search_path = ''
as $$ delete from storage.objects where bucket_id='product-media' and name=p_path $$;
grant execute on function public.test_delete_product_media_object(text) to authenticated;
