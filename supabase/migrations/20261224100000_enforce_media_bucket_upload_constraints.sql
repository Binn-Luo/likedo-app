-- Enforce server-side upload limits that match the mobile client policy.
-- Product media already has a 10 MiB image-only limit and is intentionally unchanged.

update storage.buckets
set
  file_size_limit = 5242880,
  allowed_mime_types = array[
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/heic'
  ]::text[]
where id = 'avatars';

update storage.buckets
set
  file_size_limit = 47185920,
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
  if not exists (select 1 from storage.buckets where id = 'avatars') then
    raise exception 'Required storage bucket "avatars" does not exist';
  end if;
  if not exists (select 1 from storage.buckets where id = 'post-media') then
    raise exception 'Required storage bucket "post-media" does not exist';
  end if;
end
$$;
