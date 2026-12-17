
create table public.post_media (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  owner_id uuid not null references public.profiles(id) on delete cascade,
  bucket_id text not null default 'post-media'
    check (bucket_id = 'post-media'),
  object_path text not null,
  media_type text not null
    check (media_type in ('image', 'video', 'audio', 'file')),
  mime_type text,
  file_size_bytes bigint
    check (file_size_bytes is null or file_size_bytes > 0),
  width integer
    check (width is null or width > 0),
  height integer
    check (height is null or height > 0),
  duration_ms bigint
    check (duration_ms is null or duration_ms > 0),
  thumbnail_path text,
  sort_order integer not null default 0
    check (sort_order >= 0),
  is_primary boolean not null default false,
  created_at timestamptz not null default now(),
  constraint post_media_object_path_owner_check
    check (split_part(object_path, '/', 1) = owner_id::text),
  constraint post_media_object_path_unique
    unique (bucket_id, object_path),
  constraint post_media_post_order_unique
    unique (post_id, sort_order)
);

create index post_media_post_id_sort_order_idx
  on public.post_media (post_id, sort_order);
create index post_media_owner_id_idx
  on public.post_media (owner_id);

create unique index post_media_one_primary_per_post_idx
  on public.post_media (post_id)
  where is_primary;

alter table public.post_media enable row level security;

grant select on public.post_media to anon, authenticated;
grant insert, update, delete on public.post_media to authenticated;

create policy "guests read media for public posts"
on public.post_media
for select to anon
using (
  exists (
    select 1 from public.posts p
    where p.id = post_media.post_id
      and p.visibility = 'public'
  )
);

create policy "users read media for visible posts"
on public.post_media
for select to authenticated
using (
  exists (
    select 1 from public.posts p
    where p.id = post_media.post_id
      and (
        p.author_id = (select auth.uid())
        or p.visibility = 'public'
        or (
          p.visibility = 'followers'
          and exists (
            select 1 from public.follows f
            where f.follower_id = (select auth.uid())
              and f.following_id = p.author_id
          )
        )
      )
  )
);

create policy "users insert media for own posts"
on public.post_media
for insert to authenticated
with check (
  owner_id = (select auth.uid())
  and exists (
    select 1 from public.posts p
    where p.id = post_media.post_id
      and p.author_id = (select auth.uid())
  )
);

create policy "users update media for own posts"
on public.post_media
for update to authenticated
using (
  owner_id = (select auth.uid())
  and exists (
    select 1 from public.posts p
    where p.id = post_media.post_id
      and p.author_id = (select auth.uid())
  )
)
with check (
  owner_id = (select auth.uid())
  and exists (
    select 1 from public.posts p
    where p.id = post_media.post_id
      and p.author_id = (select auth.uid())
  )
);

create policy "users delete media for own posts"
on public.post_media
for delete to authenticated
using (
  owner_id = (select auth.uid())
  and exists (
    select 1 from public.posts p
    where p.id = post_media.post_id
      and p.author_id = (select auth.uid())
  )
);

insert into public.post_media (
  post_id, owner_id, bucket_id, object_path, media_type,
  mime_type, thumbnail_path, sort_order, is_primary, created_at
)
select
  p.id,
  p.author_id,
  'post-media',
  p.media_url,
  case
    when p.content_type in ('video', 'short_video', 'live') then 'video'
    when lower(p.media_url) ~ '\.(mp3|m4a|aac|wav|ogg)(\?|$)' then 'audio'
    when lower(p.media_url) ~ '\.(png|jpe?g|gif|webp|avif|heic)(\?|$)' then 'image'
    else 'file'
  end,
  null,
  p.thumbnail_url,
  0,
  true,
  p.created_at
from public.posts p
where p.media_url is not null
on conflict (bucket_id, object_path) do nothing;

create or replace function private.can_read_post_media(object_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select
    exists (
      select 1
      from public.posts p
      where p.media_url = object_name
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
        and pm.object_path = object_name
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
$function$;

grant usage on schema public to anon, authenticated;
grant usage on schema private to anon, authenticated;
grant execute on function private.can_read_post_media(text) to anon, authenticated;
