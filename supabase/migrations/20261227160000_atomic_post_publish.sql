-- Atomically finalize a durable post draft. The draft row is the idempotency
-- key: concurrent/retried requests serialize on its row lock and return one post.
alter table public.post_drafts
  add column if not exists published_post_id uuid,
  add column if not exists published_at timestamptz;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.post_drafts'::regclass
      and conname = 'post_drafts_published_post_id_fkey'
  ) then
    alter table public.post_drafts
      add constraint post_drafts_published_post_id_fkey
      foreign key (published_post_id) references public.posts(id)
      on delete set null;
  end if;
end;
$$;

create unique index if not exists post_drafts_published_post_id_unique
  on public.post_drafts(published_post_id)
  where published_post_id is not null;

create index if not exists post_drafts_unpublished_author_updated_idx
  on public.post_drafts(author_id, updated_at desc)
  where published_at is null;

create or replace function public.publish_post_from_draft(
  p_draft_id uuid,
  p_thumbnail_path text default null,
  p_latitude double precision default null,
  p_longitude double precision default null
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_draft public.post_drafts%rowtype;
  v_post_id uuid;
  v_primary_path text;
begin
  if v_user_id is null then
    raise exception 'AUTHENTICATION_REQUIRED';
  end if;

  if (p_latitude is null) <> (p_longitude is null) then
    raise exception 'LOCATION_COORDINATES_INCOMPLETE';
  end if;

  if p_thumbnail_path is not null
     and pg_catalog.split_part(p_thumbnail_path, '/', 1) <> v_user_id::text then
    raise exception 'THUMBNAIL_OWNER_MISMATCH';
  end if;

  select d.*
    into v_draft
  from public.post_drafts d
  where d.id = p_draft_id
    and d.author_id = v_user_id
  for update;

  if not found then
    raise exception 'DRAFT_NOT_FOUND_OR_NOT_OWNED';
  end if;

  -- A successful previous call is returned unchanged. A deleted post must not
  -- silently turn a previously published draft back into a new publish.
  if v_draft.published_at is not null then
    if v_draft.published_post_id is not null then
      return v_draft.published_post_id;
    end if;
    raise exception 'DRAFT_ALREADY_PUBLISHED_POST_MISSING';
  end if;

  if exists (
    select 1
    from public.post_draft_media dm
    where dm.draft_id = p_draft_id
      and (dm.author_id <> v_user_id or dm.upload_state <> 'uploaded')
  ) then
    raise exception 'DRAFT_MEDIA_NOT_READY';
  end if;

  select dm.object_path
    into v_primary_path
  from public.post_draft_media dm
  where dm.draft_id = p_draft_id
    and dm.author_id = v_user_id
    and dm.upload_state = 'uploaded'
  order by dm.is_primary desc, dm.sort_order asc, dm.id
  limit 1;

  v_primary_path := coalesce(v_primary_path, v_draft.media_object_path);

  insert into public.posts (
    author_id, content_type, title, description, media_url,
    thumbnail_url, visibility, category
  )
  values (
    v_user_id,
    v_draft.content_type,
    coalesce(v_draft.title, ''),
    v_draft.description,
    v_primary_path,
    p_thumbnail_path,
    v_draft.visibility,
    v_draft.category
  )
  returning id into v_post_id;

  if exists (
    select 1 from public.post_draft_media dm
    where dm.draft_id = p_draft_id and dm.author_id = v_user_id
  ) then
    insert into public.post_media (
      post_id, owner_id, bucket_id, object_path, media_type, mime_type,
      file_size_bytes, thumbnail_path, sort_order, is_primary
    )
    select
      v_post_id,
      dm.author_id,
      'post-media',
      dm.object_path,
      case
        when dm.mime_type like 'image/%' then 'image'
        when dm.mime_type like 'video/%' then 'video'
        when dm.mime_type like 'audio/%' then 'audio'
        else 'file'
      end,
      dm.mime_type,
      dm.file_size_bytes,
      case when dm.is_primary then p_thumbnail_path else null end,
      dm.sort_order,
      dm.is_primary
    from public.post_draft_media dm
    where dm.draft_id = p_draft_id
      and dm.author_id = v_user_id
      and dm.upload_state = 'uploaded'
    order by dm.sort_order, dm.id;
  elsif v_primary_path is not null
        and v_draft.media_mime_type is not null
        and v_draft.media_size_bytes is not null then
    insert into public.post_media (
      post_id, owner_id, bucket_id, object_path, media_type, mime_type,
      file_size_bytes, thumbnail_path, sort_order, is_primary
    )
    values (
      v_post_id,
      v_user_id,
      'post-media',
      v_primary_path,
      case
        when v_draft.media_mime_type like 'image/%' then 'image'
        when v_draft.media_mime_type like 'video/%' then 'video'
        when v_draft.media_mime_type like 'audio/%' then 'audio'
        else 'file'
      end,
      v_draft.media_mime_type,
      v_draft.media_size_bytes,
      p_thumbnail_path,
      0,
      true
    );
  end if;

  -- Location is intentionally stored only for public posts, matching the
  -- existing post_locations RLS contract and coarse-location trigger.
  if p_latitude is not null
     and v_draft.visibility = 'public' then
    insert into public.post_locations (
      post_id, author_id, latitude, longitude
    )
    values (
      v_post_id, v_user_id, p_latitude, p_longitude
    );
  end if;

  update public.post_drafts
  set published_post_id = v_post_id,
      published_at = pg_catalog.now(),
      updated_at = pg_catalog.now()
  where id = p_draft_id
    and author_id = v_user_id;

  return v_post_id;
end;
$function$;

revoke all on function public.publish_post_from_draft(uuid, text, double precision, double precision)
  from public, anon, authenticated;
grant execute on function public.publish_post_from_draft(uuid, text, double precision, double precision)
  to authenticated;

comment on function public.publish_post_from_draft(uuid, text, double precision, double precision)
  is 'Atomically creates a post, its media/location rows, and marks its owned draft published. Draft ID is the retry/idempotency key.';
