\set ON_ERROR_STOP on
set role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
select auth.uid() as authenticated_test_user;
select count(*) as recoverable_storage_rows
from public.post_draft_media dm
join public.post_drafts d on d.id=dm.draft_id
where dm.author_id=auth.uid() and d.author_id=auth.uid()
  and dm.upload_state='pending'
  and split_part(dm.object_path,'/',1)=auth.uid()::text
  and exists(select 1 from storage.objects o where o.bucket_id='post-media' and o.name=dm.object_path);
create temporary table recovery_result(recovered integer, discarded integer);
insert into recovery_result
select recovered_uploads, discarded_uploads
from public.recover_post_draft_media_uploads();
select * from recovery_result;

do $$ begin
  if (select recovered from recovery_result) <> 1 then
    raise exception 'completed_storage_upload_was_not_recovered';
  end if;
  if (select discarded from recovery_result) <> 1 then
    raise exception 'stale_missing_upload_was_not_discarded';
  end if;
  if not exists(select 1 from public.post_draft_media where id='a1000000-0000-4000-8000-000000000001' and upload_state='uploaded') then
    raise exception 'storage_proof_did_not_mark_upload_complete';
  end if;
  if exists(select 1 from public.post_draft_media where id='b1000000-0000-4000-8000-000000000002') then
    raise exception 'stale_missing_receipt_not_removed';
  end if;
  if exists(select 1 from public.post_drafts where id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' and (media_object_path is not null or media_mime_type is not null or media_size_bytes is not null)) then
    raise exception 'stale_legacy_media_pointer_was_not_cleared';
  end if;
  if not exists(select 1 from public.post_draft_media where id='c1000000-0000-4000-8000-000000000003' and upload_state='pending') then
    raise exception 'one_hour_grace_period_not_respected';
  end if;
end $$;

select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',false);
do $$ declare v_recovered integer; v_discarded integer; begin
  select recovered_uploads,discarded_uploads into v_recovered,v_discarded
  from public.recover_post_draft_media_uploads();
  if v_recovered <> 0 or v_discarded <> 0 then
    raise exception 'recovery_crossed_account_boundary';
  end if;
  if not exists(select 1 from public.post_draft_media where id='d1000000-0000-4000-8000-000000000004' and upload_state='pending') then
    raise exception 'other_accounts_pending_upload_was_modified';
  end if;
end $$;
reset role;
