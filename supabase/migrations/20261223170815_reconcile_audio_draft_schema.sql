-- Forward-only reconciliation for the production state observed on 2026-12-18.
-- Do NOT replay historical migrations 20261216073000 / 20261216090000 blindly.
-- This migration is intentionally idempotent for the missing draft objects and
-- upgrades the live post-media authorization helper before enabling audio posts.

create table if not exists public.post_drafts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  content_type text not null,
  title text not null default '',
  description text,
  visibility text not null default 'public',
  media_object_path text,
  media_mime_type text,
  media_size_bytes bigint,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint post_drafts_media_metadata_check check (
    (media_object_path is null and media_mime_type is null and media_size_bytes is null)
    or (media_object_path is not null and media_mime_type is not null and media_size_bytes is not null)
  ),
  constraint post_drafts_owner_path_check check (
    media_object_path is null or split_part(media_object_path, '/', 1) = author_id::text
  ),
  constraint post_drafts_visibility_check check (
    visibility in ('public', 'followers', 'private')
  )
);

create index if not exists post_drafts_author_updated_idx
  on public.post_drafts(author_id, updated_at desc);

alter table public.post_drafts enable row level security;
drop policy if exists "users manage own post drafts" on public.post_drafts;
create policy "users manage own post drafts"
  on public.post_drafts for all to authenticated
  using (author_id = (select auth.uid()))
  with check (author_id = (select auth.uid()));
revoke all on public.post_drafts from anon, authenticated;
grant select, insert, update, delete on public.post_drafts to authenticated;

create table if not exists public.post_draft_media (
  id uuid primary key default gen_random_uuid(),
  draft_id uuid not null references public.post_drafts(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete cascade,
  object_path text not null,
  mime_type text not null,
  file_size_bytes bigint not null check (file_size_bytes > 0),
  sort_order integer not null default 0 check (sort_order >= 0),
  is_primary boolean not null default false,
  created_at timestamptz not null default now(),
  constraint post_draft_media_owner_path_check
    check (split_part(object_path, '/', 1) = author_id::text)
);

create index if not exists post_draft_media_draft_order_idx
  on public.post_draft_media(draft_id, sort_order, id);

alter table public.post_draft_media enable row level security;
drop policy if exists "users manage own post draft media" on public.post_draft_media;
create policy "users manage own post draft media"
  on public.post_draft_media for all to authenticated
  using (author_id = (select auth.uid()))
  with check (
    author_id = (select auth.uid())
    and exists (
      select 1 from public.post_drafts d
      where d.id = draft_id and d.author_id = (select auth.uid())
    )
  );
revoke all on public.post_draft_media from anon, authenticated;
grant select, insert, update, delete on public.post_draft_media to authenticated;

-- Preserve public/follower/owner rules while allowing private thumbnails.
create or replace function private.can_read_post_media(object_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    exists (
      select 1
      from public.posts p
      where (p.media_url = object_name or p.thumbnail_url = object_name)
        and (
          p.author_id = auth.uid()
          or p.visibility = 'public'
          or (
            p.visibility = 'followers'
            and exists (
              select 1 from public.follows f
              where f.follower_id = auth.uid()
                and f.following_id = p.author_id
            )
          )
        )
    )
    or exists (
      select 1
      from public.post_media pm
      join public.posts p on p.id = pm.post_id
      where pm.bucket_id = 'post-media'
        and (pm.object_path = object_name or pm.thumbnail_path = object_name)
        and (
          p.author_id = auth.uid()
          or p.visibility = 'public'
          or (
            p.visibility = 'followers'
            and exists (
              select 1 from public.follows f
              where f.follower_id = auth.uid()
                and f.following_id = p.author_id
            )
          )
        )
    );
$$;

-- Add audio MIME types without widening the bucket to public access.
update storage.buckets
set allowed_mime_types = case
      when allowed_mime_types is null then array[
        'image/jpeg','image/png','image/webp','image/heic',
        'video/mp4','video/quicktime','video/x-m4v','video/webm','video/x-matroska',
        'audio/mpeg','audio/mp4','audio/aac','audio/wav'
      ]::text[]
      else (
        select array_agg(distinct allowed_type order by allowed_type)
        from unnest(allowed_mime_types || array[
          'audio/mpeg','audio/mp4','audio/aac','audio/wav'
        ]::text[]) as allowed_type
      )
    end,
    file_size_limit = least(coalesce(file_size_limit, 47185920), 47185920)
where id = 'post-media';

do $$
begin
  if not exists (select 1 from storage.buckets where id = 'post-media') then
    raise exception 'POST_MEDIA_BUCKET_MISSING';
  end if;
end;
$$;

alter table public.posts
  drop constraint if exists posts_content_type_check;
alter table public.posts
  add constraint posts_content_type_check
  check (content_type = any (array[
    'video','short_video','live','image_text','text','collection','product','audio'
  ]::text[]));

alter table public.post_drafts
  drop constraint if exists post_drafts_content_type_check;
alter table public.post_drafts
  add constraint post_drafts_content_type_check
  check (content_type = any (array[
    'short_video','video','image_text','text','audio'
  ]::text[]));

-- Fail closed if a pre-existing partial table is missing fields expected by app code.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='post_drafts' and column_name='author_id'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='post_drafts' and column_name='media_object_path'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='post_draft_media' and column_name='author_id'
  ) then
    raise exception 'POST_DRAFT_SCHEMA_INCOMPLETE';
  end if;
end;
$$;
