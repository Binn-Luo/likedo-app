create role anon nologin;
create role authenticated nologin;

create schema auth;
create table auth.users (id uuid primary key);
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;
grant usage on schema auth to authenticated;
grant execute on function auth.uid() to authenticated;

create table public.posts (
  id uuid primary key,
  author_id uuid not null,
  visibility text not null
);
alter table public.posts enable row level security;
grant select on public.posts to authenticated;
create policy test_posts_visible_to_owner_or_public
  on public.posts for select to authenticated
  using (visibility = 'public' or author_id = auth.uid());

insert into auth.users (id) values
  ('11111111-1111-4111-8111-111111111111'),
  ('22222222-2222-4222-8222-222222222222');

insert into public.posts (id, author_id, visibility) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '22222222-2222-4222-8222-222222222222', 'public'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '22222222-2222-4222-8222-222222222222', 'private');

\ir ../migrations/20261224120000_add_user_watch_history.sql

do $$
begin
  if has_function_privilege('anon', 'public.record_post_view(uuid)', 'EXECUTE') then
    raise exception 'anon must not execute record_post_view';
  end if;
  if not has_function_privilege('authenticated', 'public.record_post_view(uuid)', 'EXECUTE') then
    raise exception 'authenticated must execute record_post_view';
  end if;
end;
$$;

set role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);
select public.record_post_view('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select public.record_post_view('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select public.record_post_view('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');

do $$
begin
  if (select count(*) from public.user_watch_history) <> 1 then
    raise exception 'viewer should only have one visible history row';
  end if;
  if (select view_count from public.user_watch_history
      where post_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa') <> 2 then
    raise exception 'repeat views must increment view_count';
  end if;
  if exists (select 1 from public.user_watch_history
             where post_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb') then
    raise exception 'private post must not be recorded when not visible';
  end if;
end;
$$;

select set_config('request.jwt.claim.sub', '22222222-2222-4222-8222-222222222222', false);
do $$
begin
  if (select count(*) from public.user_watch_history) <> 0 then
    raise exception 'a different account must not read another user watch history';
  end if;
end;
$$;
reset role;
