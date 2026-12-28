set role authenticated;

do $$
declare
  v_owner uuid := '00000000-0000-0000-0000-000000000001';
  v_other uuid := '00000000-0000-0000-0000-000000000002';
  v_upload_id uuid;
  v_orphan_id uuid;
  v_url text := 'https://project.supabase.co/storage/v1/object/public/avatars/00000000-0000-0000-0000-000000000001/avatar-one.png';
  v_avatar_url text;
  v_visible_count integer;
begin
  perform set_config('request.jwt.claim.sub', v_owner::text, false);

  if has_table_privilege(
    'authenticated',
    'public.profile_avatar_uploads',
    'UPDATE'
  ) then
    raise exception 'clients must not self-certify avatar upload state';
  end if;

  insert into public.profile_avatar_uploads (owner_id, object_path)
  values (v_owner, '00000000-0000-0000-0000-000000000001/avatar-one.png')
  returning id into v_upload_id;

  begin
    perform public.attach_profile_avatar_upload(v_upload_id, v_url);
    raise exception 'pending upload must not be attachable';
  exception when others then
    if sqlerrm = 'pending upload must not be attachable' then raise; end if;
    if sqlerrm not like '%missing or not ready%' then raise; end if;
  end;

  perform public.mark_profile_avatar_upload_uploaded(v_upload_id);

  begin
    perform public.attach_profile_avatar_upload(
      v_upload_id,
      'https://project.supabase.co/storage/v1/object/public/avatars/00000000-0000-0000-0000-000000000001/other-image.png'
    );
    raise exception 'mismatched avatar URL must be rejected';
  exception when others then
    if sqlerrm = 'mismatched avatar URL must be rejected' then raise; end if;
    if sqlerrm not like '%URL does not match%' then raise; end if;
  end;

  perform public.attach_profile_avatar_upload(v_upload_id, v_url);
  select avatar_url into v_avatar_url
  from public.profiles where id = v_owner;
  if v_avatar_url <> v_url then
    raise exception 'avatar URL was not attached to the owner profile';
  end if;
  if exists (
    select 1 from public.profile_avatar_uploads where id = v_upload_id
  ) then
    raise exception 'successful attach must delete the staged receipt';
  end if;

  insert into public.profile_avatar_uploads (owner_id, object_path)
  values (v_owner, '00000000-0000-0000-0000-000000000001/orphan.png')
  returning id into v_orphan_id;

  perform set_config('request.jwt.claim.sub', v_other::text, false);
  select count(*) into v_visible_count
  from public.profile_avatar_uploads where id = v_orphan_id;
  if v_visible_count <> 0 then
    raise exception 'another account must not read the owner upload receipt';
  end if;

  begin
    perform public.mark_profile_avatar_upload_uploaded(v_orphan_id);
    raise exception 'another account must not advance the owner upload receipt';
  exception when others then
    if sqlerrm = 'another account must not advance the owner upload receipt' then raise; end if;
    if sqlerrm not like '%not found%' then raise; end if;
  end;
end
$$;

reset role;
