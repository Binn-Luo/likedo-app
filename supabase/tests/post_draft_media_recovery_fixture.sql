create extension if not exists pgcrypto;
do $$ begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
end $$;
create schema if not exists auth;
create or replace function auth.uid() returns uuid language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
grant usage on schema auth to authenticated;
grant execute on function auth.uid() to authenticated;
create schema if not exists storage;
create table storage.objects(
  bucket_id text not null,
  name text not null,
  primary key(bucket_id,name)
);
create table public.post_drafts(
  id uuid primary key,
  author_id uuid not null,
  media_object_path text,
  media_mime_type text,
  media_size_bytes bigint,
  created_at timestamptz not null default now()
);
create table public.post_draft_media(
  id uuid primary key default gen_random_uuid(),
  draft_id uuid not null references public.post_drafts(id) on delete cascade,
  author_id uuid not null,
  object_path text not null,
  upload_state text not null default 'uploaded',
  created_at timestamptz not null default now()
);
create or replace function public.test_count_recoverable_post_draft_media()
returns integer language sql security definer set search_path = ''
as $$
  select count(*)::integer
  from public.post_draft_media dm
  join public.post_drafts d on d.id=dm.draft_id
  where dm.author_id=auth.uid() and d.author_id=auth.uid()
    and dm.upload_state='pending'
    and pg_catalog.split_part(dm.object_path,'/',1)=auth.uid()::text
    and exists(select 1 from storage.objects o where o.bucket_id='post-media' and o.name=dm.object_path)
$$;
grant execute on function public.test_count_recoverable_post_draft_media() to authenticated;
alter table public.post_drafts enable row level security;
alter table public.post_draft_media enable row level security;
create policy drafts_owner on public.post_drafts for all to authenticated
  using(author_id=(select auth.uid())) with check(author_id=(select auth.uid()));
create policy draft_media_owner on public.post_draft_media for all to authenticated
  using(author_id=(select auth.uid())) with check(author_id=(select auth.uid()));
grant usage on schema public to authenticated;
grant select,insert,update,delete on public.post_drafts to authenticated;
grant select,insert,update,delete on public.post_draft_media to authenticated;

insert into public.post_drafts(id,author_id,media_object_path,media_mime_type,media_size_bytes) values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',null,null,null),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111/missing.jpg','image/jpeg',2048),
 ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','11111111-1111-4111-8111-111111111111',null,null,null),
 ('dddddddd-dddd-4ddd-8ddd-dddddddddddd','22222222-2222-4222-8222-222222222222',null,null,null);
insert into public.post_draft_media(id,draft_id,author_id,object_path,upload_state,created_at) values
 ('a1000000-0000-4000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111/recovered.jpg','pending',now()-interval '2 hours'),
 ('b1000000-0000-4000-8000-000000000002','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111/missing.jpg','pending',now()-interval '2 hours'),
 ('c1000000-0000-4000-8000-000000000003','cccccccc-cccc-4ccc-8ccc-cccccccccccc','11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111/recent.jpg','pending',now()),
 ('d1000000-0000-4000-8000-000000000004','dddddddd-dddd-4ddd-8ddd-dddddddddddd','22222222-2222-4222-8222-222222222222','22222222-2222-4222-8222-222222222222/other.jpg','pending',now()-interval '2 hours');
insert into storage.objects(bucket_id,name) values
 ('post-media','11111111-1111-4111-8111-111111111111/recovered.jpg'),
 ('post-media','11111111-1111-4111-8111-111111111111/recent.jpg'),
 ('post-media','22222222-2222-4222-8222-222222222222/other.jpg');
