-- Verify existing and future public tables cannot be truncated or
-- given trigger/reference privileges by API roles.
do $$
declare
  table_name text;
begin
  foreach table_name in array array['posts', 'post_media', 'products'] loop
    if has_table_privilege('anon', format('public.%I', table_name), 'truncate')
       or has_table_privilege('authenticated', format('public.%I', table_name), 'truncate')
       or has_table_privilege('anon', format('public.%I', table_name), 'references')
       or has_table_privilege('authenticated', format('public.%I', table_name), 'references')
       or has_table_privilege('anon', format('public.%I', table_name), 'trigger')
       or has_table_privilege('authenticated', format('public.%I', table_name), 'trigger') then
      raise exception 'TEST_FAILED: unsafe client table privilege remains on %', table_name;
    end if;
    if current_setting('server_version_num')::integer >= 170000
       and (has_table_privilege('anon', format('public.%I', table_name), 'maintain')
         or has_table_privilege('authenticated', format('public.%I', table_name), 'maintain')) then
      raise exception 'TEST_FAILED: MAINTAIN privilege remains on %', table_name;
    end if;
  end loop;

  -- Ordinary post_media read/write grants must remain available; RLS still
  -- decides which rows the signed-in user can access.
  if not has_table_privilege('authenticated', 'public.post_media', 'select')
     or not has_table_privilege('authenticated', 'public.post_media', 'insert')
     or not has_table_privilege('authenticated', 'public.post_media', 'update')
     or not has_table_privilege('authenticated', 'public.post_media', 'delete') then
    raise exception 'TEST_FAILED: expected ordinary authenticated post_media privileges were removed';
  end if;
end;
$$;

-- A new table created by postgres after the migration must not inherit the
-- unsafe privileges through default ACLs.
create table public.created_after_hardening (id bigint primary key);
do $$
begin
  if has_table_privilege('anon', 'public.created_after_hardening', 'truncate')
     or has_table_privilege('authenticated', 'public.created_after_hardening', 'truncate')
     or has_table_privilege('anon', 'public.created_after_hardening', 'references')
     or has_table_privilege('authenticated', 'public.created_after_hardening', 'references')
     or has_table_privilege('anon', 'public.created_after_hardening', 'trigger')
     or has_table_privilege('authenticated', 'public.created_after_hardening', 'trigger') then
    raise exception 'TEST_FAILED: unsafe default table privileges remain for newly created tables';
  end if;
  if current_setting('server_version_num')::integer >= 170000
     and (has_table_privilege('anon', 'public.created_after_hardening', 'maintain')
       or has_table_privilege('authenticated', 'public.created_after_hardening', 'maintain')) then
    raise exception 'TEST_FAILED: MAINTAIN default privilege remains for new tables';
  end if;
end;
$$;

select 'PUBLIC_TABLE_PRIVILEGE_HARDENING_OK' as result;
