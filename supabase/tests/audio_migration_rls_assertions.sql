-- Run after test_audio_migration_contract() has committed its fixtures.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', true);

do $$
begin
  if (select count(*) from public.post_drafts) <> 1 then
    raise exception 'TEST_FAILED: owner cannot read own draft';
  end if;
  if (select count(*) from public.post_draft_media) <> 1 then
    raise exception 'TEST_FAILED: owner cannot read own draft media';
  end if;
  begin
    insert into public.post_drafts(author_id, content_type, title)
    values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'audio', 'cross-owner');
    raise exception 'TEST_FAILED: authenticated user inserted another user draft';
  exception when insufficient_privilege then
    null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
do $$
begin
  if (select count(*) from public.post_drafts) <> 0 then
    raise exception 'TEST_FAILED: another user can read private draft';
  end if;
  if (select count(*) from public.post_draft_media) <> 0 then
    raise exception 'TEST_FAILED: another user can read private draft media';
  end if;
end;
$$;
rollback;
