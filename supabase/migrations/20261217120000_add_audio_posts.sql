-- Independent audio posts share the existing private post-media bucket and RLS.
-- This migration is additive; do not replay the repository migration history blindly
-- against production while its migration ledger is being reconciled.

alter table public.posts
  drop constraint if exists posts_content_type_check;

alter table public.posts
  add constraint posts_content_type_check
  check (
    content_type = any (
      array[
        'video',
        'short_video',
        'live',
        'image_text',
        'text',
        'collection',
        'product',
        'audio'
      ]::text[]
    )
  );

alter table public.post_drafts
  drop constraint if exists post_drafts_content_type_check;

alter table public.post_drafts
  add constraint post_drafts_content_type_check
  check (
    content_type = any (
      array[
        'short_video',
        'video',
        'image_text',
        'text',
        'audio'
      ]::text[]
    )
  );

-- Keep existing bucket restrictions and extend them for audio formats.
-- A NULL MIME allowlist is replaced with the app's explicit image/video/audio allowlist.
update storage.buckets
set allowed_mime_types = case
      when allowed_mime_types is null then array[
        'image/jpeg',
        'image/png',
        'image/webp',
        'image/heic',
        'video/mp4',
        'video/quicktime',
        'video/x-m4v',
        'video/webm',
        'video/x-matroska',
        'audio/mpeg',
        'audio/mp4',
        'audio/aac',
        'audio/wav',
        'audio/ogg',
        'audio/flac'
      ]::text[]
      else (
        select array_agg(distinct allowed_type order by allowed_type)
        from unnest(
          allowed_mime_types || array[
            'audio/mpeg',
            'audio/mp4',
            'audio/aac',
            'audio/wav',
            'audio/ogg',
            'audio/flac'
          ]::text[]
        ) as allowed_type
      )
    end,
    file_size_limit = least(coalesce(file_size_limit, 47185920), 47185920)
where id = 'post-media';

do $$
begin
  if not exists (
    select 1 from storage.buckets where id = 'post-media'
  ) then
    raise exception 'POST_MEDIA_BUCKET_MISSING';
  end if;
end;
$$;
