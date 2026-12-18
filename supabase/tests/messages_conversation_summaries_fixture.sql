create extension if not exists pgcrypto;

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
end
$$;

create schema if not exists auth;
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

create table public.profiles (
  id uuid primary key,
  username text not null,
  display_name text,
  avatar_url text
);
create table public.conversations (
  id uuid primary key,
  is_group boolean not null default false,
  title text,
  updated_at timestamptz not null default now()
);
create table public.conversation_members (
  conversation_id uuid not null references public.conversations(id),
  user_id uuid not null references public.profiles(id),
  primary key (conversation_id, user_id)
);
create table public.messages (
  id uuid primary key,
  conversation_id uuid not null references public.conversations(id),
  content text not null,
  created_at timestamptz not null
);

insert into public.profiles(id, username, display_name, avatar_url) values
  ('00000000-0000-0000-0000-000000000001', 'alice', 'Alice', 'https://example.com/a.png'),
  ('00000000-0000-0000-0000-000000000002', 'bob', 'Bob', null),
  ('00000000-0000-0000-0000-000000000003', 'carol', 'Carol', null);

insert into public.conversations(id, is_group, title, updated_at) values
  ('10000000-0000-0000-0000-000000000001', false, null, '2026-12-18T10:00:00Z'),
  ('10000000-0000-0000-0000-000000000002', true, 'Private group', '2026-12-18T09:00:00Z');

insert into public.conversation_members(conversation_id, user_id) values
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002'),
  ('10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000001'),
  ('10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000003');

insert into public.messages(id, conversation_id, content, created_at) values
  ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'Old preview', '2026-12-18T09:00:00Z'),
  ('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', 'Newest preview', '2026-12-18T09:30:00Z'),
  ('20000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000002', 'Group preview', '2026-12-18T08:30:00Z');
