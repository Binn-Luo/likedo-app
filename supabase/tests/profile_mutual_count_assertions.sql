do $$
declare
  actual bigint;
begin
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
  select public.get_profile_mutual_following_count('00000000-0000-0000-0000-000000000001')
    into actual;
  if actual <> 2 then
    raise exception 'expected 2 reciprocal follows for self, got %', actual;
  end if;

  select public.get_profile_mutual_following_count('00000000-0000-0000-0000-000000000002')
    into actual;
  if actual <> 0 then
    raise exception 'must not reveal another user mutual count, got %', actual;
  end if;

  if has_function_privilege('anon', 'public.get_profile_mutual_following_count(uuid)', 'EXECUTE') then
    raise exception 'anon must not execute mutual-following count RPC';
  end if;
  if not has_function_privilege('authenticated', 'public.get_profile_mutual_following_count(uuid)', 'EXECUTE') then
    raise exception 'authenticated must be able to execute mutual-following count RPC';
  end if;
end
$$;
