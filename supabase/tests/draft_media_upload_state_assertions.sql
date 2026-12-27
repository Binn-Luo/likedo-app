-- Run after migration 20261227143000_track_draft_media_upload_state.sql.
-- These assertions verify the durable state contract and fail closed if
-- the migration was not applied completely.
do $$
declare
  v_default text;
  v_not_null boolean;
  v_has_check boolean;
  v_has_pending_index boolean;
begin
  select column_default, is_nullable = 'NO'
    into v_default, v_not_null
  from information_schema.columns
  where table_schema = 'public'
    and table_name = 'post_draft_media'
    and column_name = 'upload_state';

  if v_default is null or v_default not like '%uploaded%' or not v_not_null then
    raise exception 'DRAFT_MEDIA_UPLOAD_STATE_COLUMN_INVALID';
  end if;

  select exists (
    select 1 from pg_constraint
    where conrelid = 'public.post_draft_media'::regclass
      and conname = 'post_draft_media_upload_state_check'
  ) into v_has_check;

  if not v_has_check then
    raise exception 'DRAFT_MEDIA_UPLOAD_STATE_CHECK_MISSING';
  end if;

  select exists (
    select 1 from pg_indexes
    where schemaname = 'public'
      and tablename = 'post_draft_media'
      and indexname = 'post_draft_media_pending_recovery_idx'
  ) into v_has_pending_index;

  if not v_has_pending_index then
    raise exception 'DRAFT_MEDIA_PENDING_RECOVERY_INDEX_MISSING';
  end if;

  if exists (
    select 1 from public.post_draft_media
    where upload_state not in ('pending', 'uploaded')
  ) then
    raise exception 'DRAFT_MEDIA_UPLOAD_STATE_INVALID_VALUE';
  end if;
end;
$$;
