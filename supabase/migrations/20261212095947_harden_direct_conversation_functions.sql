
create or replace function public.find_or_create_direct_conversation(other_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  me uuid := auth.uid();
  found_id uuid;
begin
  if me is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  if other_user_id is null then
    raise exception 'Recipient is required' using errcode = '22004';
  end if;

  if other_user_id = me then
    raise exception 'Cannot message yourself' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.profiles p where p.id = other_user_id
  ) then
    raise exception 'Recipient not found' using errcode = 'P0002';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      least(me::text, other_user_id::text) || ':' ||
      greatest(me::text, other_user_id::text),
      0
    )
  );

  select c.id
    into found_id
  from public.conversations c
  join public.conversation_members a
    on a.conversation_id = c.id and a.user_id = me
  join public.conversation_members b
    on b.conversation_id = c.id and b.user_id = other_user_id
  where c.is_group = false
    and (
      select count(*)
      from public.conversation_members m
      where m.conversation_id = c.id
    ) = 2
  order by c.created_at asc
  limit 1;

  if found_id is not null then
    return found_id;
  end if;

  insert into public.conversations(is_group)
  values (false)
  returning id into found_id;

  insert into public.conversation_members(conversation_id, user_id)
  values (found_id, me), (found_id, other_user_id);

  return found_id;
end;
$function$;

create or replace function public.can_read_post_media(object_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.posts p
    where p.media_url = object_name
      and (
        p.author_id = auth.uid()
        or p.visibility = 'public'
        or (
          p.visibility = 'followers'
          and exists (
            select 1
            from public.follows f
            where f.follower_id = auth.uid()
              and f.following_id = p.author_id
          )
        )
      )
  );
$function$;

create or replace function public.is_conversation_member(target_conversation_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.conversation_members m
    where m.conversation_id = target_conversation_id
      and m.user_id = auth.uid()
  );
$function$;

create index if not exists conversation_members_user_id_conversation_id_idx
on public.conversation_members (user_id, conversation_id);
