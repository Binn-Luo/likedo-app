do $$
declare
  rows_count integer;
  preview text;
  member_data jsonb;
begin
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
  select count(*) into rows_count from public.get_conversation_summaries();
  if rows_count <> 2 then
    raise exception 'member should see exactly two conversations, got %', rows_count;
  end if;

  select s.last_message, s.other_members
    into preview, member_data
  from public.get_conversation_summaries() s
  where s.id = '10000000-0000-0000-0000-000000000001';
  if preview <> 'Newest preview' then
    raise exception 'expected newest message preview, got %', preview;
  end if;
  if jsonb_array_length(member_data) <> 1
     or member_data->0->>'username' <> 'bob' then
    raise exception 'direct conversation peer details are incorrect: %', member_data;
  end if;

  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', false);
  select count(*) into rows_count from public.get_conversation_summaries();
  if rows_count <> 1 then
    raise exception 'bob should see only the direct conversation, got %', rows_count;
  end if;

  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000003', false);
  select count(*) into rows_count from public.get_conversation_summaries();
  if rows_count <> 1 then
    raise exception 'carol should see only the group conversation, got %', rows_count;
  end if;

  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', false);
  select count(*) into rows_count from public.get_conversation_summaries();
  if rows_count <> 0 then
    raise exception 'non-member must not see conversations, got %', rows_count;
  end if;

  if has_function_privilege('anon', 'public.get_conversation_summaries()', 'EXECUTE') then
    raise exception 'anon must not execute conversation summaries RPC';
  end if;
  if not has_function_privilege('authenticated', 'public.get_conversation_summaries()', 'EXECUTE') then
    raise exception 'authenticated must execute conversation summaries RPC';
  end if;
end
$$;
