
alter table public.conversations
  add column if not exists title text,
  add column if not exists created_by uuid references public.profiles(id) on delete set null;

create or replace function private.create_group_conversation(
  member_ids uuid[],
  group_title text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  me uuid := auth.uid();
  new_conversation_id uuid;
  participant_count integer;
  missing_count integer;
  clean_title text := nullif(pg_catalog.btrim(group_title), '');
begin
  if me is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if clean_title is null or pg_catalog.char_length(clean_title) > 60 then
    raise exception 'Group title must contain 1 to 60 characters' using errcode = '22023';
  end if;
  if member_ids is null then
    raise exception 'At least one other member is required' using errcode = '22023';
  end if;

  select count(distinct candidate_id)
    into participant_count
  from pg_catalog.unnest(member_ids) as candidates(candidate_id)
  where candidate_id is not null and candidate_id <> me;

  if participant_count < 1 or participant_count > 49 then
    raise exception 'A group must contain 2 to 50 members including its creator' using errcode = '22023';
  end if;

  select count(*)
    into missing_count
  from (
    select distinct candidate_id
    from pg_catalog.unnest(member_ids) as candidates(candidate_id)
    where candidate_id is not null and candidate_id <> me
  ) requested
  where not exists (
    select 1 from public.profiles p where p.id = requested.candidate_id
  );

  if missing_count > 0 then
    raise exception 'One or more members do not exist' using errcode = 'P0002';
  end if;

  insert into public.conversations(is_group, title, created_by)
  values (true, clean_title, me)
  returning id into new_conversation_id;

  insert into public.conversation_members(conversation_id, user_id)
  values (new_conversation_id, me)
  on conflict do nothing;

  insert into public.conversation_members(conversation_id, user_id)
  select new_conversation_id, candidate_id
  from (
    select distinct candidate_id
    from pg_catalog.unnest(member_ids) as candidates(candidate_id)
    where candidate_id is not null and candidate_id <> me
  ) requested
  on conflict do nothing;

  return new_conversation_id;
end;
$function$;

revoke all on function private.create_group_conversation(uuid[], text) from public;
grant execute on function private.create_group_conversation(uuid[], text) to authenticated;

create or replace function public.create_group_conversation(
  member_ids uuid[],
  group_title text
)
returns uuid
language sql
set search_path = ''
as $function$
  select private.create_group_conversation(member_ids, group_title);
$function$;

revoke all on function public.create_group_conversation(uuid[], text) from public;
grant execute on function public.create_group_conversation(uuid[], text) to authenticated;

create or replace function private.mark_conversation_read(target_conversation_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if target_conversation_id is null
     or not private.is_conversation_member(target_conversation_id) then
    raise exception 'Conversation not found' using errcode = 'P0002';
  end if;

  update public.messages
  set read_at = pg_catalog.now()
  where conversation_id = target_conversation_id
    and sender_id <> me
    and read_at is null;
end;
$function$;

revoke all on function private.mark_conversation_read(uuid) from public;
grant execute on function private.mark_conversation_read(uuid) to authenticated;

create or replace function public.mark_conversation_read(target_conversation_id uuid)
returns void
language sql
set search_path = ''
as $function$
  select private.mark_conversation_read(target_conversation_id);
$function$;

revoke all on function public.mark_conversation_read(uuid) from public;
grant execute on function public.mark_conversation_read(uuid) to authenticated;

do $publication$
begin
  if exists (select 1 from pg_catalog.pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1
       from pg_catalog.pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'messages'
     ) then
    execute 'alter publication supabase_realtime add table public.messages';
  end if;
end;
$publication$;
