create table if not exists public.user_watch_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  last_viewed_at timestamptz not null default now(),
  view_count integer not null default 1 check (view_count > 0),
  created_at timestamptz not null default now(),
  unique (user_id, post_id)
);

create index if not exists user_watch_history_user_last_viewed_idx
  on public.user_watch_history (user_id, last_viewed_at desc);

alter table public.user_watch_history enable row level security;

revoke all on public.user_watch_history from anon, authenticated;
grant select, insert, update, delete on public.user_watch_history to authenticated;

drop policy if exists user_watch_history_select_own on public.user_watch_history;
create policy user_watch_history_select_own
  on public.user_watch_history for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists user_watch_history_insert_own on public.user_watch_history;
create policy user_watch_history_insert_own
  on public.user_watch_history for insert
  to authenticated
  with check (
    auth.uid() = user_id
    and exists (select 1 from public.posts p where p.id = post_id)
  );

drop policy if exists user_watch_history_update_own on public.user_watch_history;
create policy user_watch_history_update_own
  on public.user_watch_history for update
  to authenticated
  using (auth.uid() = user_id)
  with check (
    auth.uid() = user_id
    and exists (select 1 from public.posts p where p.id = post_id)
  );

drop policy if exists user_watch_history_delete_own on public.user_watch_history;
create policy user_watch_history_delete_own
  on public.user_watch_history for delete
  to authenticated
  using (auth.uid() = user_id);

create or replace function public.record_post_view(p_post_id uuid)
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'AUTH_REQUIRED';
  end if;

  -- The posts query is subject to the caller's RLS visibility rules.
  if not exists (select 1 from public.posts p where p.id = p_post_id) then
    return;
  end if;

  insert into public.user_watch_history (user_id, post_id, last_viewed_at, view_count)
  values (v_user_id, p_post_id, now(), 1)
  on conflict (user_id, post_id)
  do update set
    last_viewed_at = excluded.last_viewed_at,
    view_count = public.user_watch_history.view_count + 1;
end;
$$;

revoke all on function public.record_post_view(uuid) from public, anon;
grant execute on function public.record_post_view(uuid) to authenticated;
