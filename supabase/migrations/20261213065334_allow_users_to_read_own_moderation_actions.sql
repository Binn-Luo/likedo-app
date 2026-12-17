
grant select (
  id, target_type, target_id, action_type, reason_code,
  reason_details, starts_at, ends_at, created_at
) on public.moderation_actions to authenticated;

create policy "users read moderation actions against their own account or content"
on public.moderation_actions
for select to authenticated
using (
  (target_type = 'user' and target_id = (select auth.uid()))
  or (target_type = 'post' and exists (
    select 1 from public.posts p
    where p.id = moderation_actions.target_id
      and p.author_id = (select auth.uid())
  ))
  or (target_type = 'comment' and exists (
    select 1 from public.comments c
    where c.id = moderation_actions.target_id
      and c.user_id = (select auth.uid())
  ))
);
