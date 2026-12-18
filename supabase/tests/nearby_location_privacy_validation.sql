-- Run after 20261218170000_nearby_post_location_privacy.sql in an isolated database.
begin;

do $$
declare
  table_def text;
  function_def text;
begin
  if not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relname = 'post_locations'
      and c.relrowsecurity
  ) then
    raise exception 'post_locations must have RLS enabled';
  end if;

  if has_table_privilege('anon', 'public.post_locations', 'SELECT')
     or has_table_privilege('authenticated', 'public.post_locations', 'SELECT') then
    raise exception 'post_locations must not be directly readable';
  end if;

  if not has_function_privilege(
    'anon',
    'public.fetch_nearby_post_ids(double precision,double precision,integer,integer,integer)',
    'EXECUTE'
  ) then
    raise exception 'anonymous nearby RPC execution must be granted';
  end if;

  select pg_get_functiondef(
    'public.coarsen_post_location()'::regprocedure
  ) into function_def;
  if position('round' in lower(function_def)) = 0 then
    raise exception 'post coordinates must be coarsened on write';
  end if;

  select pg_get_functiondef(
    'public.fetch_nearby_post_ids(double precision,double precision,integer,integer,integer)'::regprocedure
  ) into function_def;
  if position('security definer' in lower(function_def)) = 0
     or position('set search_path' in lower(function_def)) = 0 then
    raise exception 'nearby RPC must be isolated SECURITY DEFINER';
  end if;
end;
$$;

rollback;
