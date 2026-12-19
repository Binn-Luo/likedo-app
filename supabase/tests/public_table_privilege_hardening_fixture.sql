-- Isolated PostgreSQL 17 fixture for client table privilege hardening.
create role anon nologin;
create role authenticated nologin;

create table public.posts (id bigint generated always as identity primary key);
create table public.post_media (id bigint generated always as identity primary key);
create table public.products (id bigint generated always as identity primary key);
alter table public.posts enable row level security;
alter table public.post_media enable row level security;
alter table public.products enable row level security;

-- Model the unsafe ACLs observed on the production project.
grant select on public.posts to anon;
grant select, insert, update, delete, truncate, references, trigger, maintain
  on public.post_media to anon, authenticated;
grant select, insert, update, delete, truncate, references, trigger, maintain
  on public.products to authenticated;

alter default privileges for role postgres in schema public
  grant truncate, references, trigger, maintain on tables to anon, authenticated;
