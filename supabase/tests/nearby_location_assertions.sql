-- Run after the nearby migration in the isolated PostgreSQL fixture.
begin;

insert into auth.users(id) values
  ('00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000002'),
  ('00000000-0000-0000-0000-000000000003'),
  ('00000000-0000-0000-0000-000000000004');
insert into public.profiles(id) values
  ('00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000002'),
  ('00000000-0000-0000-0000-000000000003'),
  ('00000000-0000-0000-0000-000000000004');
insert into public.posts(id, author_id, visibility, content_type) values
  ('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','public','text'),
  ('10000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000002','private','text'),
  ('10000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000003','public','text'),
  ('10000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000004','public','product');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
set role authenticated;
insert into public.post_locations(post_id, author_id, latitude, longitude)
values (
  '10000000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000001',
  1.352812,
  103.819923
);
reset role;

-- Seed a private post with a location as the migration owner. The RPC must
-- still exclude it, and a post without a location must never be discovered.
insert into public.post_locations(post_id, author_id, latitude, longitude)
values
  ('10000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000002',1.35,103.82),
  ('10000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000003',2.00,104.00),
  ('10000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000004',1.35,103.82);

do $nearby$
declare
  rounded_lat numeric;
  rounded_lon numeric;
  nearby_ids uuid[];
begin
  select latitude, longitude into rounded_lat, rounded_lon
  from public.post_locations
  where post_id = '10000000-0000-0000-0000-000000000001';
  if rounded_lat <> 1.35 or rounded_lon <> 103.82 then
    raise exception 'post coordinates were not coarsened: %, %', rounded_lat, rounded_lon;
  end if;

  if has_table_privilege('anon','public.post_locations','SELECT')
     or has_table_privilege('authenticated','public.post_locations','SELECT') then
    raise exception 'post location table must not be directly readable';
  end if;
  if has_table_privilege('authenticated','public.post_locations','DELETE') then
    raise exception 'location deletion must use the owner-checked RPC';
  end if;
  if not has_function_privilege('authenticated','public.remove_nearby_post_location(uuid)','EXECUTE')
     or has_function_privilege('anon','public.remove_nearby_post_location(uuid)','EXECUTE') then
    raise exception 'location removal RPC must be authenticated-only';
  end if;

  if not has_function_privilege(
    'anon',
    'public.fetch_nearby_post_ids(double precision,double precision,integer,integer,integer)',
    'EXECUTE'
  ) then
    raise exception 'anonymous nearby RPC must be executable';
  end if;

  select array_agg(post_id) into nearby_ids
  from public.fetch_nearby_post_ids(1.3528,103.8199,25,20,0);
  if nearby_ids is distinct from array['10000000-0000-0000-0000-000000000001'::uuid] then
    raise exception 'nearby RPC leaked private or distant posts: %', nearby_ids;
  end if;

  if exists (
    select 1 from public.fetch_nearby_post_ids(1.3528,103.8199,500,100,0)
    where post_id = '10000000-0000-0000-0000-000000000003'
  ) then
    raise exception 'nearby RPC radius must be capped and distant posts excluded';
  end if;
end;
$nearby$;

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
set role authenticated;
select public.remove_nearby_post_location('10000000-0000-0000-0000-000000000001');
reset role;
do $nearby$
begin
  if exists (select 1 from public.post_locations where post_id = '10000000-0000-0000-0000-000000000001') then
    raise exception 'creator removal RPC did not delete the location';
  end if;
end;
$nearby$;

rollback;
