-- Minimal fixture matching the inspected live production schema before reconciliation.
create extension if not exists pgcrypto;
create role anon nologin;
create role authenticated nologin;

create schema auth;
create table auth.users (id uuid primary key default gen_random_uuid());
create or replace function auth.uid()
returns uuid language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
grant usage on schema auth to anon, authenticated;
grant execute on function auth.uid() to anon, authenticated;

create schema private;
create schema storage;
create table storage.buckets (
  id text primary key,
  name text not null,
  public boolean not null default false,
  file_size_limit bigint,
  allowed_mime_types text[]
);
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('post-media','post-media',false,null,null);

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade
);
create table public.follows (
  follower_id uuid not null,
  following_id uuid not null,
  primary key(follower_id,following_id)
);
create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id),
  content_type text not null,
  visibility text not null default 'public',
  media_url text,
  thumbnail_url text,
  created_at timestamptz not null default now(),
  like_count integer not null default 0,
  comment_count integer not null default 0,
  constraint posts_content_type_check check (
    content_type = any(array[
      'video','short_video','live','image_text','text','collection','product'
    ]::text[])
  ),
  constraint posts_visibility_check check (visibility in ('public','followers','private')),
  constraint posts_like_count_check check (like_count >= 0),
  constraint posts_comment_count_check check (comment_count >= 0)
);
create table public.post_media (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  owner_id uuid not null references auth.users(id) on delete cascade,
  bucket_id text not null default 'post-media',
  object_path text not null,
  media_type text not null check(media_type in ('image','video','audio')),
  mime_type text,
  file_size_bytes bigint,
  width integer,
  height integer,
  duration_ms bigint,
  thumbnail_path text,
  sort_order integer not null default 0,
  is_primary boolean not null default false,
  created_at timestamptz not null default now()
);

-- Current production helper shape: primary paths only, no thumbnail paths.
create or replace function private.can_read_post_media(object_name text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.posts p
    where p.media_url = object_name
      and (p.author_id = auth.uid() or p.visibility = 'public'
        or (p.visibility = 'followers' and exists (
          select 1 from public.follows f
          where f.follower_id = auth.uid() and f.following_id = p.author_id
        )))
  ) or exists (
    select 1 from public.post_media pm
    join public.posts p on p.id = pm.post_id
    where pm.bucket_id = 'post-media' and pm.object_path = object_name
      and (p.author_id = auth.uid() or p.visibility = 'public'
        or (p.visibility = 'followers' and exists (
          select 1 from public.follows f
          where f.follower_id = auth.uid() and f.following_id = p.author_id
        )))
  );
$$;
grant usage on schema public, private to anon, authenticated;
