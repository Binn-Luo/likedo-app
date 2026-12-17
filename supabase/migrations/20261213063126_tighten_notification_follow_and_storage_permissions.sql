
-- A recipient may mark a notification read, but must not rewrite its identity or payload.
revoke update on table public.notifications from authenticated;
grant update (is_read) on table public.notifications to authenticated;

-- A user cannot follow themselves.
alter table public.follows
  add constraint follows_no_self_follow
  check (follower_id <> following_id);

-- Permit deletion only within the authenticated user's own Storage folder.
create policy "users delete own avatar folder"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create policy "users delete own post media"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'post-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);
