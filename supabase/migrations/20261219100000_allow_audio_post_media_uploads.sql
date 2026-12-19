-- Keep the server-side post-media MIME allowlist aligned with the audio formats
-- accepted by MediaUploadPolicy and the create-post editor.
-- Preserve the existing 45 MiB size limit and all image/video formats.
update storage.buckets
set file_size_limit = 47185920,
    allowed_mime_types = array[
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
      'audio/wav'
    ]::text[]
where id = 'post-media';

do $$
begin
  if not exists (select 1 from storage.buckets where id = 'post-media') then
    raise exception 'POST_MEDIA_BUCKET_MISSING';
  end if;
end;
$$;
