
create or replace function private.get_profile_social_stats(target_user_id uuid)
returns table (
  followers_count bigint,
  following_count bigint,
  public_posts_count bigint,
  public_likes_count bigint,
  viewer_follows_target boolean,
  target_follows_viewer boolean,
  are_mutual boolean
)
language sql
stable
security definer
set search_path = ''
as $function$
  select
    (select count(*) from public.follows f where f.following_id = target_user_id),
    (select count(*) from public.follows f where f.follower_id = target_user_id),
    (select count(*) from public.posts p where p.author_id = target_user_id and p.visibility = 'public'),
    (select coalesce(sum(p.like_count), 0) from public.posts p where p.author_id = target_user_id and p.visibility = 'public'),
    coalesce((select exists (
      select 1 from public.follows f
      where f.follower_id = auth.uid() and f.following_id = target_user_id
    )), false),
    coalesce((select exists (
      select 1 from public.follows f
      where f.follower_id = target_user_id and f.following_id = auth.uid()
    )), false),
    coalesce((select exists (
      select 1 from public.follows f1
      where f1.follower_id = auth.uid() and f1.following_id = target_user_id
    ) and exists (
      select 1 from public.follows f2
      where f2.follower_id = target_user_id and f2.following_id = auth.uid()
    )), false);
$function$;

revoke all on function private.get_profile_social_stats(uuid) from public, anon, authenticated;
grant usage on schema private to anon, authenticated;
grant execute on function private.get_profile_social_stats(uuid) to anon, authenticated;

create or replace function public.get_profile_social_stats(target_user_id uuid)
returns table (
  followers_count bigint,
  following_count bigint,
  public_posts_count bigint,
  public_likes_count bigint,
  viewer_follows_target boolean,
  target_follows_viewer boolean,
  are_mutual boolean
)
language sql
stable
security invoker
set search_path = ''
as $function$
  select * from private.get_profile_social_stats(target_user_id);
$function$;

revoke all on function public.get_profile_social_stats(uuid) from public, anon, authenticated;
grant execute on function public.get_profile_social_stats(uuid) to anon, authenticated;

create index comments_parent_post_idx
  on public.comments (parent_id, post_id);
