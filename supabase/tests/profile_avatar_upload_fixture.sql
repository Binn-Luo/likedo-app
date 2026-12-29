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
grant usage on schema auth to authenticated;
grant execute on function auth.uid() to authenticated;

create schema if not exists storage;
create table storage.objects (
  bucket_id text not null,
  name text not null,
  primary key (bucket_id, name)
);

create table public.profiles (
  id uuid primary key,
  avatar_url text
);
alter table public.profiles enable row level security;
grant select, update on public.profiles to authenticated;
create policy "profile owner can read own profile"
on public.profiles for select to authenticated
using (id = (select auth.uid()));
create policy "profile owner can update own profile"
on public.profiles for update to authenticated
using (id = (select auth.uid()))
with check (id = (select auth.uid()));

insert into public.profiles (id) values
  ('00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000002');

insert into storage.objects (bucket_id, name) values
  ('avatars', '00000000-0000-0000-0000-000000000001/avatar-one.png');
