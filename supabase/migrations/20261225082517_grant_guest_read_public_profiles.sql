-- The public profile read policy already restricts guests to the public profile surface.
-- Grant the API role table-level SELECT so PostgREST can evaluate that RLS policy.
grant select on table public.profiles to anon;
