create table if not exists public.post_drafts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  content_type text not null check (content_type in ('short_video','video','image_text','text')),
  title text not null default '',
  description text,
  visibility text not null default 'public' check (visibility in ('public','followers','private')),
  media_object_path text,
  media_mime_type text,
  media_size_bytes bigint check (media_size_bytes is null or media_size_bytes > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint post_drafts_media_metadata_check check (
    (media_object_path is null and media_mime_type is null and media_size_bytes is null)
    or (media_object_path is not null and media_mime_type is not null and media_size_bytes is not null)
  ),
  constraint post_drafts_owner_path_check check (
    media_object_path is null or split_part(media_object_path, '/', 1) = author_id::text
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
