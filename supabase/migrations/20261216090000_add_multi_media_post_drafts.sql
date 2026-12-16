-- Allow Storage RLS to authorize private thumbnails as well as primary media.
-- Without these references, a private video's thumbnail can fail signed-URL creation
-- when its thumbnail object is distinct from the post's primary media object.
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
      where (
          p.media_url = object_name
          or p.thumbnail_url = object_name
        )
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
        and (
          pm.object_path = object_name
          or pm.thumbnail_path = object_name
        )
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

-- Enforce the same upload ceiling and MIME allowlist on the Storage service.
-- Client checks improve UX; this bucket configuration is the server-side boundary.
update storage.buckets
set file_size_limit = 47185920,
    allowed_mime_types = array[
      'image/jpeg',
      'image/png',
      'image/webp',
      'image/heic',
      'video/mp4',
      'video/quicktime',
      'video/x-m4v',
      'video/webm',
      'video/x-matroska'
    ]::text[]
where id = 'post-media';

do $$
begin
  if not exists (select 1 from storage.buckets where id = 'post-media') then
    raise exception 'POST_MEDIA_BUCKET_MISSING';
  end if;
end;
$$;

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

-- Backfill existing single-media drafts so old drafts remain editable.
insert into public.post_draft_media (
  draft_id, author_id, object_path, mime_type, file_size_bytes, sort_order, is_primary
)
select
  d.id, d.author_id, d.media_object_path, d.media_mime_type, d.media_size_bytes, 0, true
from public.post_drafts d
where d.media_object_path is not null
  and d.media_mime_type is not null
  and d.media_size_bytes is not null
  and not exists (
    select 1 from public.post_draft_media m where m.draft_id = d.id
  );
