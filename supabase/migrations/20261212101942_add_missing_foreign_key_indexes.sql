
create index if not exists bookmarks_user_id_idx on public.bookmarks (user_id);
create index if not exists comments_parent_id_idx on public.comments (parent_id);
create index if not exists comments_user_id_idx on public.comments (user_id);
create index if not exists follows_following_id_idx on public.follows (following_id);
create index if not exists messages_sender_id_idx on public.messages (sender_id);
create index if not exists notifications_actor_id_idx on public.notifications (actor_id);
create index if not exists notifications_comment_id_idx on public.notifications (comment_id);
create index if not exists notifications_post_id_idx on public.notifications (post_id);
create index if not exists notifications_recipient_id_idx on public.notifications (recipient_id);
create index if not exists post_likes_user_id_idx on public.post_likes (user_id);
