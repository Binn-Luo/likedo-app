-- Recover interrupted post-draft media uploads without trusting client-supplied paths.
-- A one-hour grace period avoids racing an upload that is still in progress.
create or replace function public.recover_post_draft_media_uploads()
returns table(recovered_uploads integer, discarded_uploads integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_recovered integer := 0;
  v_discarded integer := 0;
begin
  if v_user_id is null then
    raise exception 'AUTHENTICATION_REQUIRED';
  end if;

  update public.post_draft_media dm
  set upload_state = 'uploaded'
  from public.post_drafts d
  where dm.draft_id = d.id
    and dm.author_id = v_user_id
    and d.author_id = v_user_id
    and dm.upload_state = 'pending'
    and pg_catalog.split_part(dm.object_path, '/', 1) = v_user_id::text
    and exists (
      select 1
      from storage.objects o
      where o.bucket_id = 'post-media'
        and o.name = dm.object_path
    );
  get diagnostics v_recovered = row_count;

  -- Clear legacy single-media columns before deleting the failed receipt.
  -- PostDraft.fromMap supports legacy rows, so leaving this path behind would
  -- incorrectly resurrect a missing upload as if it were already uploaded.
  update public.post_drafts d
  set media_object_path = null,
      media_mime_type = null,
      media_size_bytes = null
  where d.author_id = v_user_id
    and exists (
      select 1
      from public.post_draft_media dm
      where dm.draft_id = d.id
        and dm.author_id = v_user_id
        and dm.upload_state = 'pending'
        and dm.object_path = d.media_object_path
        and dm.created_at < pg_catalog.now() - interval '1 hour'
        and pg_catalog.split_part(dm.object_path, '/', 1) = v_user_id::text
        and not exists (
          select 1
          from storage.objects o
          where o.bucket_id = 'post-media'
            and o.name = dm.object_path
        )
    );

  delete from public.post_draft_media dm
  using public.post_drafts d
  where dm.draft_id = d.id
    and dm.author_id = v_user_id
    and d.author_id = v_user_id
    and dm.upload_state = 'pending'
    and dm.created_at < pg_catalog.now() - interval '1 hour'
    and pg_catalog.split_part(dm.object_path, '/', 1) = v_user_id::text
    and not exists (
      select 1
      from storage.objects o
      where o.bucket_id = 'post-media'
        and o.name = dm.object_path
    );
  get diagnostics v_discarded = row_count;

  return query select v_recovered, v_discarded;
end;
$function$;

revoke all on function public.recover_post_draft_media_uploads()
  from public, anon, authenticated;
grant execute on function public.recover_post_draft_media_uploads()
  to authenticated;

comment on function public.recover_post_draft_media_uploads()
  is 'Owner-scoped recovery of post draft media: confirms completed Storage uploads and discards stale pending rows after a one-hour grace period.';
