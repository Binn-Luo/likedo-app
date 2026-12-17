
drop policy if exists "users delete own bookmarks" on public.bookmarks;
create policy "users delete own bookmarks" on public.bookmarks
for delete to authenticated
using (user_id = (select auth.uid()));

drop policy if exists "users read own bookmarks" on public.bookmarks;
create policy "users read own bookmarks" on public.bookmarks
for select to authenticated
using (user_id = (select auth.uid()));

drop policy if exists "users delete own comments" on public.comments;
create policy "users delete own comments" on public.comments
for delete to authenticated
using (user_id = (select auth.uid()));

drop policy if exists "users follow as self" on public.follows;
create policy "users follow as self" on public.follows
for insert to authenticated
with check (follower_id = (select auth.uid()));

drop policy if exists "users unfollow as self" on public.follows;
create policy "users unfollow as self" on public.follows
for delete to authenticated
using (follower_id = (select auth.uid()));

drop policy if exists "members send own messages" on public.messages;
create policy "members send own messages" on public.messages
for insert to authenticated
with check (
  sender_id = (select auth.uid())
  and is_conversation_member(conversation_id)
);

drop policy if exists "recipients read notifications" on public.notifications;
create policy "recipients read notifications" on public.notifications
for select to authenticated
using (recipient_id = (select auth.uid()));

drop policy if exists "recipients update notifications" on public.notifications;
create policy "recipients update notifications" on public.notifications
for update to authenticated
using (recipient_id = (select auth.uid()))
with check (recipient_id = (select auth.uid()));

drop policy if exists "users unlike as self" on public.post_likes;
create policy "users unlike as self" on public.post_likes
for delete to authenticated
using (user_id = (select auth.uid()));

drop policy if exists "public and own posts readable" on public.posts;
create policy "public and own posts readable" on public.posts
for select to authenticated
using (
  visibility = 'public'
  or author_id = (select auth.uid())
  or (
    visibility = 'followers'
    and exists (
      select 1 from public.follows f
      where f.follower_id = (select auth.uid())
        and f.following_id = posts.author_id
    )
  )
);

drop policy if exists "users create own posts" on public.posts;
create policy "users create own posts" on public.posts
for insert to authenticated
with check (author_id = (select auth.uid()));

drop policy if exists "users delete own posts" on public.posts;
create policy "users delete own posts" on public.posts
for delete to authenticated
using (author_id = (select auth.uid()));

drop policy if exists "users update own posts" on public.posts;
create policy "users update own posts" on public.posts
for update to authenticated
using (author_id = (select auth.uid()))
with check (author_id = (select auth.uid()));

drop policy if exists "users insert own profile" on public.profiles;
drop policy if exists "users insert own profile" on public.profiles;
drop policy if exists "users insert own profile" on public.profiles;
drop policy if exists "users insert own profile" on public.profiles;

drop policy if exists "users insert own profile" on public.profiles;
