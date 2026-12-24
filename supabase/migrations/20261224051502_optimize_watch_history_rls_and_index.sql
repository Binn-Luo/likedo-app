create index if not exists user_watch_history_post_id_idx
  on public.user_watch_history (post_id);

drop policy if exists user_watch_history_select_own on public.user_watch_history;
create policy user_watch_history_select_own
  on public.user_watch_history for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists user_watch_history_insert_own on public.user_watch_history;
create policy user_watch_history_insert_own
  on public.user_watch_history for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.posts p where p.id = post_id)
  );

drop policy if exists user_watch_history_update_own on public.user_watch_history;
create policy user_watch_history_update_own
  on public.user_watch_history for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.posts p where p.id = post_id)
  );

drop policy if exists user_watch_history_delete_own on public.user_watch_history;
create policy user_watch_history_delete_own
  on public.user_watch_history for delete
  to authenticated
  using ((select auth.uid()) = user_id);
