create extension if not exists pgcrypto;

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
end;
$$;

create schema auth;
create table auth.users (id uuid primary key);
create or replace function auth.uid()
returns uuid language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
grant usage on schema auth to anon, authenticated;
grant execute on function auth.uid() to anon, authenticated;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade
);
create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id),
  content_type text not null,
  title text not null default '',
  description text,
  media_url text,
  thumbnail_url text,
  visibility text not null default 'public',
  category text,
  created_at timestamptz not null default now()
);
create table public.post_drafts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id),
  content_type text not null,
  title text not null default '',
  description text,
  visibility text not null default 'public',
  category text,
  media_object_path text,
  media_mime_type text,
  media_size_bytes bigint,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.post_draft_media (
  id uuid primary key default gen_random_uuid(),
  draft_id uuid not null references public.post_drafts(id) on delete cascade,
  author_id uuid not null references auth.users(id),
  object_path text not null,
  mime_type text not null,
  file_size_bytes bigint not null,
  sort_order integer not null default 0,
  is_primary boolean not null default false,
  upload_state text not null default 'uploaded'
);
create table public.post_media (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  owner_id uuid not null references public.profiles(id),
  bucket_id text not null default 'post-media',
  object_path text not null,
  media_type text not null,
  mime_type text,
  file_size_bytes bigint,
  thumbnail_path text,
  sort_order integer not null default 0,
  is_primary boolean not null default false,
  unique (post_id, sort_order),
  unique (bucket_id, object_path)
);
create table public.post_locations (
  post_id uuid primary key references public.posts(id) on delete cascade,
  author_id uuid not null references auth.users(id),
  latitude numeric(5,2) not null check (latitude between -90 and 90),
  longitude numeric(5,2) not null check (longitude between -180 and 180)
);
create unique index post_media_one_primary_per_post_idx
  on public.post_media(post_id) where is_primary;

alter table public.post_drafts enable row level security;
alter table public.posts enable row level security;
alter table public.post_media enable row level security;
alter table public.post_locations enable row level security;

create policy drafts_own on public.post_drafts for all to authenticated
  using (author_id = (select auth.uid()))
  with check (author_id = (select auth.uid()));
create policy posts_insert_own on public.posts for insert to authenticated
  with check (author_id = (select auth.uid()));
create policy posts_read_own on public.posts for select to authenticated
  using (author_id = (select auth.uid()));
create policy media_insert_own on public.post_media for insert to authenticated
  with check (owner_id = (select auth.uid()));
create policy media_read_own on public.post_media for select to authenticated
  using (owner_id = (select auth.uid()));
create policy locations_insert_own on public.post_locations for insert to authenticated
  with check (author_id = (select auth.uid()));
create policy locations_read_own on public.post_locations for select to authenticated
  using (author_id = (select auth.uid()));

grant usage on schema public to authenticated;
grant select, insert, update, delete on public.post_drafts to authenticated;
grant select, insert, update on public.post_draft_media to authenticated;
grant select, insert on public.posts to authenticated;
grant select, insert on public.post_media, public.post_locations to authenticated;
