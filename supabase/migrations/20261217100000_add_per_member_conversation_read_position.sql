-- Per-member conversation read position.
-- This replaces the global messages.read_at write as the source of truth.
-- Apply only after validating this migration in an isolated Supabase environment.

alter table public.conversation_members
  add column if not exists last_read_at timestamptz;

create index if not exists conversation_members_conversation_last_read_idx
  on public.conversation_members (conversation_id, last_read_at);

create or replace function private.mark_conversation_read(
  target_conversation_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  me uuid := auth.uid();
  affected_rows integer;
begin
  if me is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  if target_conversation_id is null then
    raise exception 'Conversation not found' using errcode = 'P0002';
  end if;

  update public.conversation_members
  set last_read_at = pg_catalog.now()
  where conversation_id = target_conversation_id
    and user_id = me;

  get diagnostics affected_rows = row_count;
  if affected_rows = 0 then
    raise exception 'Conversation not found' using errcode = 'P0002';
  end if;
end;
$function$;

revoke all on function private.mark_conversation_read(uuid) from public;
grant execute on function private.mark_conversation_read(uuid) to authenticated;

create or replace function public.mark_conversation_read(
  target_conversation_id uuid
)
returns void
language sql
set search_path = ''
as $function$
  select private.mark_conversation_read(target_conversation_id);
$function$;

revoke all on function public.mark_conversation_read(uuid) from public;
grant execute on function public.mark_conversation_read(uuid) to authenticated;

comment on column public.conversation_members.last_read_at is
  'Per-member read position. A member has read messages created at or before this timestamp.';

do $publication$
begin
  if exists (select 1 from pg_catalog.pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1
       from pg_catalog.pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'conversation_members'
     ) then
    execute 'alter publication supabase_realtime add table public.conversation_members';
  end if;
end;
$publication$;
