-- Track durable draft-media upload progress so interrupted uploads can be
-- identified and safely recovered by the owning account.
alter table public.post_draft_media
  add column if not exists upload_state text not null default 'uploaded';

update public.post_draft_media
set upload_state = 'uploaded'
where upload_state is null;

alter table public.post_draft_media
  alter column upload_state set default 'uploaded',
  alter column upload_state set not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.post_draft_media'::regclass
      and conname = 'post_draft_media_upload_state_check'
  ) then
    alter table public.post_draft_media
      add constraint post_draft_media_upload_state_check
      check (upload_state in ('pending', 'uploaded'));
  end if;
end;
$$;

create index if not exists post_draft_media_pending_recovery_idx
  on public.post_draft_media(author_id, created_at)
  where upload_state = 'pending';

comment on column public.post_draft_media.upload_state is
  'pending until the Storage object upload is confirmed; uploaded only after Storage success.';
