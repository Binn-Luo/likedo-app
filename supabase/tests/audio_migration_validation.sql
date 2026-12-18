-- Isolated PostgreSQL fixture for the audio migration chain.
-- This deliberately models only the production objects touched by the three
-- migrations under test. It is not a production bootstrap or a replacement
-- for the full Supabase schema.
create extension if not exists pgcrypto;

create role anon nologin;
create role authenticated nologin;

create schema auth;
create table auth.users (
  id uuid primary key default gen_random_uuid()
);
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

create schema private;
create schema storage;
create table storage.buckets (
  id text primary key,
  name text not null,
  public boolean not null default false,
  file_size_limit bigint,
  allowed_mime_types text[]
);
insert into storage.buckets (id, name, public)
values ('post-media', 'post-media', false);

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade
);
create table public.follows (
  follower_id uuid not null,
  following_id uuid not null,
  primary key (follower_id, following_id)
);
create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id),
  content_type text not null,
  visibility text not null default 'public',
  media_url text,
  thumbnail_url text,
  constraint posts_content_type_check check (
    content_type = any (array[
      'video','short_video','live','image_text','text','collection','product'
    ]::text[])
  )
);
create table public.post_media (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  bucket_id text not null,
  object_path text not null,
  thumbnail_path text,
  media_type text not null check (media_type in ('image','video','audio')),
  mime_type text not null
);

-- Run contract assertions after the three real repository migrations.
create or replace function public.test_audio_migration_contract()
returns void
language plpgsql
as $$
declare
  user_a uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  user_b uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  draft_id uuid;
  mime_types text[];
  audio_post_id uuid;
  private_audio_post_id uuid;
  audio_object_path text := user_a::text || '/audio/episode.mp3';
begin
  insert into auth.users(id) values (user_a), (user_b);
  insert into public.profiles(id) values (user_a), (user_b);

  -- Audio is accepted by both published posts and private drafts.
  insert into public.posts(author_id, content_type, visibility)
  values (user_a, 'audio', 'public')
  returning id into audio_post_id;

  insert into public.posts(author_id, content_type, visibility)
  values (user_a, 'audio', 'private')
  returning id into private_audio_post_id;

  insert into public.post_media(
    post_id, bucket_id, object_path, media_type, mime_type
  ) values (
    audio_post_id, 'post-media', audio_object_path, 'audio', 'audio/mpeg'
  );

  if not private.can_read_post_media(audio_object_path) then
    raise exception 'TEST_FAILED: public audio media must be readable through the existing Storage helper';
  end if;

  insert into public.post_media(
    post_id, bucket_id, object_path, media_type, mime_type
  ) values (
    private_audio_post_id, 'post-media',
    user_a::text || '/audio/private.mp3', 'audio', 'audio/mpeg'
  );

  if private.can_read_post_media(user_a::text || '/audio/private.mp3') then
    raise exception 'TEST_FAILED: private audio media must not be readable by an anonymous visitor';
  end if;

  insert into public.post_drafts(author_id, content_type, title)
  values (user_a, 'audio', 'Audio draft')
  returning id into draft_id;

  -- Unsupported values remain rejected by the CHECK constraints.
  begin
    insert into public.posts(author_id, content_type)
    values (user_a, 'unsupported');
    raise exception 'TEST_FAILED: unsupported post content_type was accepted';
  exception when check_violation then
    null;
  end;

  begin
    insert into public.post_drafts(author_id, content_type)
    values (user_a, 'unsupported');
    raise exception 'TEST_FAILED: unsupported draft content_type was accepted';
  exception when check_violation then
    null;
  end;

  -- Draft media must be owner-scoped and path-prefixed by that owner.
  insert into public.post_draft_media(
    draft_id, author_id, object_path, mime_type, file_size_bytes, is_primary
  ) values (
    draft_id, user_a, user_a::text || '/audio/sample.mp3',
    'audio/mpeg', 1024, true
  );

  begin
    insert into public.post_draft_media(
      draft_id, author_id, object_path, mime_type, file_size_bytes
    ) values (
      draft_id, user_a, user_b::text || '/audio/forbidden.mp3',
      'audio/mpeg', 1024
    );
    raise exception 'TEST_FAILED: foreign-owner object path was accepted';
  exception when check_violation then
    null;
  end;

  select allowed_mime_types into mime_types
  from storage.buckets where id = 'post-media';

  if not ('audio/mpeg' = any(mime_types))
     or not ('audio/mp4' = any(mime_types))
     or not ('audio/wav' = any(mime_types))
     or not ('audio/ogg' = any(mime_types))
     or not ('audio/flac' = any(mime_types)) then
    raise exception 'TEST_FAILED: audio MIME types missing from post-media bucket';
  end if;

  if (select public from storage.buckets where id = 'post-media') then
    raise exception 'TEST_FAILED: post-media bucket must remain private';
  end if;

  if (select file_size_limit from storage.buckets where id = 'post-media') <> 47185920 then
    raise exception 'TEST_FAILED: unexpected post-media file size limit';
  end if;

  if not (select relrowsecurity from pg_class where oid = 'public.post_drafts'::regclass)
     or not (select relrowsecurity from pg_class where oid = 'public.post_draft_media'::regclass) then
    raise exception 'TEST_FAILED: RLS must be enabled on draft tables';
  end if;

  if has_table_privilege('anon', 'public.post_drafts', 'select')
     or has_table_privilege('anon', 'public.post_draft_media', 'select') then
    raise exception 'TEST_FAILED: anon must not read private drafts';
  end if;

  raise notice 'AUDIO_MIGRATION_CONTRACT_OK post=% draft=%', audio_post_id, draft_id;
end;
$$;
