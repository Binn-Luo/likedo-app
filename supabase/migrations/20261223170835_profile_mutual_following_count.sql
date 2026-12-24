-- Return only the signed-in user's reciprocal-follow count.
-- This avoids transferring every follower/following ID to the mobile client.
create or replace function public.get_profile_mutual_following_count(target_user_id uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $function$
  select count(*)::bigint
  from public.follows f
  where target_user_id = auth.uid()
    and f.follower_id = target_user_id
    and exists (
      select 1
      from public.follows reciprocal
      where reciprocal.follower_id = f.following_id
        and reciprocal.following_id = target_user_id
    );
$function$;

revoke all on function public.get_profile_mutual_following_count(uuid) from public, anon, authenticated;
grant execute on function public.get_profile_mutual_following_count(uuid) to authenticated;
