-- Assertions after applying the forward-only reconciliation migration.
do $$
declare
  a uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  b uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  public_post uuid;
  private_post uuid;
  mime_types text[];
  helper_config text[];
begin
  insert into auth.users(id) values (a),(b);
  insert into public.profiles(id) values (a),(b);
  insert into public.posts(author_id,content_type,visibility)
    values (a,'audio','public') returning id into public_post;
  insert into public.posts(author_id,content_type,visibility)
    values (a,'audio','private') returning id into private_post;
  insert into public.post_media(post_id,owner_id,object_path,media_type,mime_type,thumbnail_path)
    values (public_post,a,a::text||'/audio/public.mp3','audio','audio/mpeg',a::text||'/audio/public-cover.jpg');
  insert into public.post_media(post_id,owner_id,object_path,media_type,mime_type)
    values (private_post,a,a::text||'/audio/private.mp3','audio','audio/mpeg');

  if not private.can_read_post_media(a::text||'/audio/public.mp3') then
    raise exception 'TEST_FAILED: public audio primary media is not readable';
  end if;
  if not private.can_read_post_media(a::text||'/audio/public-cover.jpg') then
    raise exception 'TEST_FAILED: public media thumbnail is not readable';
  end if;
  if private.can_read_post_media(a::text||'/audio/private.mp3') then
    raise exception 'TEST_FAILED: private audio leaked to anonymous visitor';
  end if;

  insert into public.post_drafts(author_id,content_type,title)
    values (a,'audio','audio draft');
  insert into public.post_draft_media(draft_id,author_id,object_path,mime_type,file_size_bytes,is_primary)
    select id,a,a::text||'/audio/draft.mp3','audio/mpeg',2048,true
    from public.post_drafts where author_id=a;

  begin
    insert into public.posts(author_id,content_type) values (a,'invalid');
    raise exception 'TEST_FAILED: unsupported post type accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.post_drafts(author_id,content_type) values (a,'invalid');
    raise exception 'TEST_FAILED: unsupported draft type accepted';
  exception when check_violation then null;
  end;

  select allowed_mime_types into mime_types from storage.buckets where id='post-media';
  if not ('audio/mpeg'=any(mime_types))
     or not ('audio/mp4'=any(mime_types))
     or not ('audio/aac'=any(mime_types))
     or not ('audio/wav'=any(mime_types))
     or not ('video/mp4'=any(mime_types))
     or not ('image/jpeg'=any(mime_types)) then
    raise exception 'TEST_FAILED: expected image/video/audio MIME types not preserved';
  end if;
  if (select public from storage.buckets where id='post-media') then
    raise exception 'TEST_FAILED: bucket must remain private';
  end if;
  if (select file_size_limit from storage.buckets where id='post-media') <> 47185920 then
    raise exception 'TEST_FAILED: unexpected bucket size limit';
  end if;
  if not (select relrowsecurity from pg_class where oid='public.post_drafts'::regclass)
     or not (select relrowsecurity from pg_class where oid='public.post_draft_media'::regclass) then
    raise exception 'TEST_FAILED: RLS is not enabled';
  end if;
  if has_table_privilege('anon','public.post_drafts','select')
     or has_table_privilege('anon','public.post_draft_media','select') then
    raise exception 'TEST_FAILED: anon has draft table privileges';
  end if;
  select proconfig into helper_config from pg_proc
  where oid='private.can_read_post_media(text)'::regprocedure;
  if helper_config is null or not ('search_path=""'=any(helper_config)) then
    raise exception 'TEST_FAILED: helper search_path is not pinned empty';
  end if;
  if not has_function_privilege('anon','private.can_read_post_media(text)','EXECUTE')
     or not has_function_privilege('authenticated','private.can_read_post_media(text)','EXECUTE') then
    raise exception 'TEST_FAILED: Storage read roles cannot execute media authorization helper';
  end if;
end;
$$;

begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
do $$
begin
  if (select count(*) from public.post_drafts) <> 1 then
    raise exception 'TEST_FAILED: owner cannot read own draft';
  end if;
  if (select count(*) from public.post_draft_media) <> 1 then
    raise exception 'TEST_FAILED: owner cannot read own draft media';
  end if;
  begin
    insert into public.post_drafts(author_id,content_type,title)
      values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','audio','cross-owner');
    raise exception 'TEST_FAILED: owner inserted another user draft';
  exception when insufficient_privilege then null;
  end;
end;
$$;
select set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
do $$
begin
  if (select count(*) from public.post_drafts) <> 0 then
    raise exception 'TEST_FAILED: cross-user draft read allowed';
  end if;
  if (select count(*) from public.post_draft_media) <> 0 then
    raise exception 'TEST_FAILED: cross-user draft-media read allowed';
  end if;
end;
$$;
rollback;


-- Verify followers-only media remains visible only to an actual follower.
do $$
declare
  a uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  b uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  c uuid := 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
  follower_post uuid;
  follower_path text := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/audio/followers.mp3';
begin
  insert into public.follows(follower_id,following_id) values (a,b);
  insert into public.posts(author_id,content_type,visibility)
    values (b,'audio','followers') returning id into follower_post;
  insert into public.post_media(post_id,owner_id,object_path,media_type,mime_type)
    values (follower_post,b,follower_path,'audio','audio/mpeg');

  perform set_config('request.jwt.claim.sub',a::text,false);
  if not private.can_read_post_media(follower_path) then
    raise exception 'TEST_FAILED: follower cannot read followers-only audio';
  end if;

  perform set_config('request.jwt.claim.sub',c::text,false);
  if private.can_read_post_media(follower_path) then
    raise exception 'TEST_FAILED: non-follower can read followers-only audio';
  end if;
end;
$$;


-- Exercise both legacy posts paths and post_media paths under real JWT identities.
-- This validates the authorization helper contract; Storage signed-URL/download
-- behavior still requires a Supabase Storage integration environment.
do $$
declare
  a uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  b uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  c uuid := 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
  follower_post uuid;
  private_post uuid;
  private_media text := a::text||'/audio/private-cover.jpg';
  follower_media text := a::text||'/audio/followers-cover.jpg';
  forged_path text := c::text||'/audio/not-owned.jpg';
begin
  insert into public.posts(author_id,content_type,visibility,media_url,thumbnail_url)
    values (a,'audio','private',a::text||'/audio/private-legacy.mp3',
            a::text||'/audio/private-legacy-cover.jpg')
    returning id into private_post;
  insert into public.post_media(post_id,owner_id,object_path,media_type,mime_type,thumbnail_path)
    values (private_post,a,a::text||'/audio/private.mp3','audio','audio/mpeg',private_media);

  perform set_config('request.jwt.claim.sub',a::text,false);
  if not private.can_read_post_media(a::text||'/audio/private.mp3')
     or not private.can_read_post_media(private_media)
     or not private.can_read_post_media(a::text||'/audio/private-legacy.mp3')
     or not private.can_read_post_media(a::text||'/audio/private-legacy-cover.jpg') then
    raise exception 'TEST_FAILED: author cannot read own private media and thumbnails';
  end if;

  perform set_config('request.jwt.claim.sub',b::text,false);
  if private.can_read_post_media(a::text||'/audio/private.mp3')
     or private.can_read_post_media(private_media)
     or private.can_read_post_media(a::text||'/audio/private-legacy-cover.jpg')
     or private.can_read_post_media(forged_path) then
    raise exception 'TEST_FAILED: non-owner or forged private media path was accepted';
  end if;

  insert into public.follows(follower_id,following_id) values (b,a);
  insert into public.posts(author_id,content_type,visibility)
    values (a,'audio','followers') returning id into follower_post;
  insert into public.post_media(post_id,owner_id,object_path,media_type,mime_type,thumbnail_path)
    values (follower_post,a,a::text||'/audio/follower-only.mp3','audio','audio/mpeg',follower_media);

  if not private.can_read_post_media(a::text||'/audio/follower-only.mp3')
     or not private.can_read_post_media(follower_media) then
    raise exception 'TEST_FAILED: follower cannot read followers-only media thumbnail';
  end if;

  perform set_config('request.jwt.claim.sub',c::text,false);
  if private.can_read_post_media(a::text||'/audio/follower-only.mp3')
     or private.can_read_post_media(follower_media) then
    raise exception 'TEST_FAILED: non-follower can read followers-only media thumbnail';
  end if;

  insert into public.posts(author_id,content_type,visibility,media_url,thumbnail_url)
    values (a,'audio','public',a::text||'/audio/legacy-public.mp3',
            a::text||'/audio/legacy-public-cover.jpg');
  perform set_config('request.jwt.claim.sub','',false);
  if not private.can_read_post_media(a::text||'/audio/legacy-public.mp3')
     or not private.can_read_post_media(a::text||'/audio/legacy-public-cover.jpg') then
    raise exception 'TEST_FAILED: anonymous visitor cannot read public legacy media thumbnail';
  end if;
end;
$$;
