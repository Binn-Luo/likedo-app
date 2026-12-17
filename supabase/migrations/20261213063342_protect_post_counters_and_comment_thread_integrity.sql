
-- Keep engagement counters server-maintained; clients may edit only content fields.
revoke update on table public.posts from authenticated;
grant update (content_type, title, description, media_url, thumbnail_url, visibility, updated_at)
on table public.posts to authenticated;

-- Profile identity and creation timestamp are not client-editable.
revoke update on table public.profiles from authenticated;
grant update (username, display_name, avatar_url, bio, updated_at)
on table public.profiles to authenticated;

-- Replies must belong to the same post as their parent comment.
alter table public.comments
  add constraint comments_id_post_id_unique unique (id, post_id);

alter table public.comments
  drop constraint comments_parent_id_fkey;

alter table public.comments
  add constraint comments_parent_same_post_fkey
  foreign key (parent_id, post_id)
  references public.comments (id, post_id)
  on delete cascade;
