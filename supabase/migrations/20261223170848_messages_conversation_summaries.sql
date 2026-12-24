-- Fetch each signed-in member's conversation previews in one bounded RPC.
-- The latest-message lookup runs server-side per conversation, avoiding a
-- client-side N+1 sequence while preserving membership isolation.

create index if not exists messages_conversation_created_at_id_idx
  on public.messages (conversation_id, created_at desc, id desc);

create or replace function public.get_conversation_summaries()
returns table (
  id uuid,
  is_group boolean,
  title text,
  updated_at timestamptz,
  last_message text,
  other_members jsonb
)
language sql
stable
security definer
set search_path = ''
as $function$
  select
    c.id,
    c.is_group,
    c.title,
    c.updated_at,
    latest.content as last_message,
    coalesce(member_list.members, '[]'::jsonb) as other_members
  from public.conversations c
  left join lateral (
    select m.content
    from public.messages m
    where m.conversation_id = c.id
    order by m.created_at desc, m.id desc
    limit 1
  ) latest on true
  left join lateral (
    select pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'username', p.username,
        'display_name', p.display_name,
        'avatar_url', p.avatar_url
      )
      order by p.username
    ) as members
    from public.conversation_members cm
    join public.profiles p on p.id = cm.user_id
    where cm.conversation_id = c.id
      and cm.user_id <> auth.uid()
  ) member_list on true
  where auth.uid() is not null
    and exists (
      select 1
      from public.conversation_members mine
      where mine.conversation_id = c.id
        and mine.user_id = auth.uid()
    )
  order by c.updated_at desc, c.id;
$function$;

revoke all on function public.get_conversation_summaries() from public, anon, authenticated;
grant execute on function public.get_conversation_summaries() to authenticated;
