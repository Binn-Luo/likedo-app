-- RLS does not protect against TRUNCATE, REFERENCES, TRIGGER, or MAINTAIN.
-- Remove these non-client privileges from API roles on existing public tables,
-- and prevent postgres-owned future public tables from inheriting them.
revoke truncate, references, trigger on all tables in schema public
  from anon, authenticated;

alter default privileges for role postgres in schema public
  revoke truncate, references, trigger on tables from anon, authenticated;

-- MAINTAIN is a PostgreSQL 17 privilege. Keep this migration compatible with
-- PostgreSQL 16 local/CI environments while removing it where supported.
do $$
begin
  if current_setting('server_version_num')::integer >= 170000 then
    execute 'revoke maintain on all tables in schema public from anon, authenticated';
    execute 'alter default privileges for role postgres in schema public revoke maintain on tables from anon, authenticated';
  end if;
end;
$$;
