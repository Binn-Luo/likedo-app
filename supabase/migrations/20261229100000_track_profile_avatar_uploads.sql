-- Durable, owner-scoped tracking for avatar uploads interrupted by account switches,
-- app termination, network loss, or a failed profile update.
create table if not exists public.profile_avatar_uploads (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  object_path text not null unique,
  upload_state text not null default 'pending'
    check (upload_state in ('pending', 'uploaded')),
  created_at timestamptz not null default now(),
  constraint profile_avatar_uploads_owner_path_check
    check (split_part(object_path, '/', 1) = owner_id::text)
);

create index if not exists profile_avatar_uploads_owner_created_idx
  on public.profile_avatar_uploads(owner_id, created_at);

alter table public.profile_avatar_uploads enable row level security;
revoke all on table public.profile_avatar_uploads from anon, authenticated;
grant select, insert, delete on table public.profile_avatar_uploads to authenticated;

create policy "users manage own staged avatar uploads"
on public.profile_avatar_uploads
for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));

-- Clients cannot self-certify an upload. This function checks that the
-- Storage object exists before advancing its owner-scoped receipt.
create or replace function public.mark_profile_avatar_upload_uploaded(
  p_upload_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_owner_id uuid := auth.uid();
  v_object_path text;
begin
  if v_owner_id is null then
    raise exception 'Authentication required';
  end if;

  select object_path
    into v_object_path
  from public.profile_avatar_uploads
  where id = p_upload_id
    and owner_id = v_owner_id
    and upload_state = 'pending'
  for update;

  if v_object_path is null then
    raise exception 'Pending avatar upload receipt not found';
  end if;

  if not exists (
    select 1
    from storage.objects
    where bucket_id = 'avatars'
      and name = v_object_path
  ) then
    raise exception 'Avatar Storage object does not exist';
  end if;

  update public.profile_avatar_uploads
  set upload_state = 'uploaded'
  where id = p_upload_id
    and owner_id = v_owner_id;
end;
$function$;

revoke all on function public.mark_profile_avatar_upload_uploaded(uuid) from public, anon;
grant execute on function public.mark_profile_avatar_upload_uploaded(uuid) to authenticated;

-- Profile update and upload receipt deletion are atomic. If the client loses
-- the response, the profile URL still proves that the object is attached.
create or replace function public.attach_profile_avatar_upload(
  p_upload_id uuid,
  p_public_url text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_owner_id uuid := auth.uid();
  v_object_path text;
begin
  if v_owner_id is null then
    raise exception 'Authentication required';
  end if;

  select object_path
    into v_object_path
  from public.profile_avatar_uploads
  where id = p_upload_id
    and owner_id = v_owner_id
    and upload_state = 'uploaded'
  for update;

  if v_object_path is null then
    raise exception 'Avatar upload receipt is missing or not ready';
  end if;

  if split_part(v_object_path, '/', 1) <> v_owner_id::text then
    raise exception 'Avatar upload ownership mismatch';
  end if;

  if p_public_url is null
     or position('/storage/v1/object/public/avatars/' in p_public_url) = 0
     or right(p_public_url, length(v_object_path)) <> v_object_path then
    raise exception 'Avatar URL does not match the staged object';
  end if;

  update public.profiles
  set avatar_url = p_public_url
  where id = v_owner_id;

  if not found then
    raise exception 'Profile does not exist';
  end if;

  delete from public.profile_avatar_uploads
  where id = p_upload_id
    and owner_id = v_owner_id;
end;
$function$;

revoke all on function public.attach_profile_avatar_upload(uuid, text) from public, anon;
grant execute on function public.attach_profile_avatar_upload(uuid, text) to authenticated;
