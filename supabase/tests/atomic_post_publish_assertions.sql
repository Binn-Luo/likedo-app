-- Run after 20261227160000_atomic_post_publish.sql.
\set ON_ERROR_STOP on

insert into auth.users(id) values
  ('11111111-1111-4111-8111-111111111111');
insert into public.profiles(id) values
  ('11111111-1111-4111-8111-111111111111');

insert into public.post_drafts(
  id, author_id, content_type, title, description, visibility, category
) values (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '11111111-1111-4111-8111-111111111111',
  'image_text', 'Atomic publish', 'Draft body', 'public', 'travel'
);

insert into public.post_draft_media(
  draft_id, author_id, object_path, mime_type, file_size_bytes,
  sort_order, is_primary, upload_state
) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
   '11111111-1111-4111-8111-111111111111',
   '11111111-1111-4111-8111-111111111111/cover.jpg',
   'image/jpeg', 2048, 0, true, 'uploaded'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
   '11111111-1111-4111-8111-111111111111',
   '11111111-1111-4111-8111-111111111111/second.jpg',
   'image/jpeg', 1024, 1, false, 'uploaded');

set role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);

create temporary table publish_result(first_id uuid, retry_id uuid);
insert into publish_result(first_id)
select public.publish_post_from_draft(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '11111111-1111-4111-8111-111111111111/cover_thumb.jpg',
  31.2304, 121.4737
);
update publish_result
set retry_id = public.publish_post_from_draft(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '11111111-1111-4111-8111-111111111111/cover_thumb.jpg',
  31.2304, 121.4737
);

do $$
declare
  v_post_id uuid;
begin
  select first_id into v_post_id from publish_result;
  if v_post_id is null or (select retry_id from publish_result) <> v_post_id then
    raise exception 'PUBLISH_RETRY_DID_NOT_RETURN_SAME_POST';
  end if;
  if (select count(*) from public.posts where id = v_post_id) <> 1 then
    raise exception 'PUBLISH_POST_DUPLICATED';
  end if;
  if (select count(*) from public.post_media where post_id = v_post_id) <> 2 then
    raise exception 'PUBLISH_MEDIA_NOT_ATOMIC';
  end if;
  if (select count(*) from public.post_locations where post_id = v_post_id) <> 1 then
    raise exception 'PUBLISH_LOCATION_NOT_ATOMIC';
  end if;
  if not exists (
    select 1 from public.post_drafts
    where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
      and published_post_id = v_post_id
      and published_at is not null
  ) then
    raise exception 'PUBLISH_DRAFT_NOT_MARKED_COMPLETE';
  end if;
end;
$$;

reset role;

-- A pending media row must reject the entire transaction without creating a post.
insert into public.post_drafts(
  id, author_id, content_type, title, visibility
) values (
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  '11111111-1111-4111-8111-111111111111',
  'video', 'Pending upload', 'public'
);
insert into public.post_draft_media(
  draft_id, author_id, object_path, mime_type, file_size_bytes,
  sort_order, is_primary, upload_state
) values (
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  '11111111-1111-4111-8111-111111111111',
  '11111111-1111-4111-8111-111111111111/pending.mp4',
  'video/mp4', 4096, 0, true, 'pending'
);

set role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);
do $$
begin
  begin
    perform public.publish_post_from_draft(
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', null, null, null
    );
    raise exception 'PENDING_MEDIA_SHOULD_NOT_PUBLISH';
  exception when others then
    if sqlerrm <> 'DRAFT_MEDIA_NOT_READY' then
      raise;
    end if;
  end;
end;
$$;
reset role;

do $$
begin
  if exists (
    select 1 from public.posts
    where title = 'Pending upload'
  ) then
    raise exception 'PENDING_MEDIA_CREATED_PARTIAL_POST';
  end if;
  if exists (
    select 1 from public.post_drafts
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and published_at is not null
  ) then
    raise exception 'PENDING_MEDIA_MARKED_PUBLISHED';
  end if;
end;
$$;

-- A location constraint failure must roll back the post and draft completion.
insert into public.post_drafts(
  id, author_id, content_type, title, visibility
) values (
  'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
  '11111111-1111-4111-8111-111111111111',
  'text', 'Invalid location rollback', 'public'
);

set role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);
do $$
begin
  begin
    perform public.publish_post_from_draft(
      'cccccccc-cccc-4ccc-8ccc-cccccccccccc', null, 120, 500
    );
    raise exception 'INVALID_LOCATION_SHOULD_FAIL';
  exception when check_violation then
    null;
  end;
end;
$$;
reset role;

do $$
begin
  if exists (select 1 from public.posts where title = 'Invalid location rollback') then
    raise exception 'FAILED_PUBLISH_LEFT_PARTIAL_POST';
  end if;
  if exists (
    select 1 from public.post_drafts
    where id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'
      and published_at is not null
  ) then
    raise exception 'FAILED_PUBLISH_MARKED_DRAFT_COMPLETE';
  end if;
end;
$$;
