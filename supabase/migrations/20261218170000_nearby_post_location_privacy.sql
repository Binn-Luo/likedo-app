-- Nearby discovery stores only a coarse, creator-shared post location.
-- A viewer's location is used only as an RPC argument and is never persisted.
-- Raw location columns are isolated from public.posts and never directly readable.

create table if not exists public.post_locations (
  post_id uuid primary key references public.posts(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete cascade,
  latitude numeric(5,2) not null check (latitude between -90 and 90),
  longitude numeric(5,2) not null check (longitude between -180 and 180),
  updated_at timestamptz not null default now()
);

create index if not exists post_locations_latitude_longitude_idx
  on public.post_locations(latitude, longitude);

create or replace function public.coarsen_post_location()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.latitude := round(new.latitude, 2);
  new.longitude := round(new.longitude, 2);
  new.updated_at := pg_catalog.now();
  return new;
end;
$$;

revoke all on function public.coarsen_post_location() from public, anon, authenticated;

drop trigger if exists post_locations_coarsen_before_write
  on public.post_locations;
create trigger post_locations_coarsen_before_write
before insert or update of latitude, longitude
on public.post_locations
for each row execute function public.coarsen_post_location();

alter table public.post_locations enable row level security;

drop policy if exists post_locations_insert_own on public.post_locations;
create policy post_locations_insert_own
on public.post_locations
for insert to authenticated
with check (
  author_id = (select auth.uid())
  and exists (
    select 1 from public.posts p
    where p.id = post_id and p.author_id = (select auth.uid())
      and p.visibility = 'public'
  )
);

drop policy if exists post_locations_update_own on public.post_locations;
create policy post_locations_update_own
on public.post_locations
for update to authenticated
using (author_id = (select auth.uid()))
with check (
  author_id = (select auth.uid())
  and exists (
    select 1 from public.posts p
    where p.id = post_id and p.author_id = (select auth.uid())
      and p.visibility = 'public'
  )
);

drop policy if exists post_locations_delete_own on public.post_locations;
create policy post_locations_delete_own
on public.post_locations
for delete to authenticated
using (author_id = (select auth.uid()));

revoke all on table public.post_locations from anon, authenticated;
grant insert, update on table public.post_locations to authenticated;

create or replace function public.fetch_nearby_post_ids(
  p_latitude double precision,
  p_longitude double precision,
  p_radius_km integer default 25,
  p_result_limit integer default 20,
  p_result_offset integer default 0
)
returns table(post_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  with viewer as (
    select
      pg_catalog.round(p_latitude::numeric, 2)::double precision as latitude,
      pg_catalog.round(p_longitude::numeric, 2)::double precision as longitude,
      least(greatest(coalesce(p_radius_km, 25), 1), 25)::double precision as radius_km,
      least(greatest(coalesce(p_result_limit, 20), 1), 50) as result_limit,
      greatest(coalesce(p_result_offset, 0), 0) as result_offset
  ),
  candidates as (
    select
      loc.post_id,
      post.created_at,
      6371.0 * pg_catalog.acos(
        least(1.0, greatest(-1.0,
          pg_catalog.sin(pg_catalog.radians(v.latitude)) * pg_catalog.sin(pg_catalog.radians(loc.latitude::double precision))
          + pg_catalog.cos(pg_catalog.radians(v.latitude)) * pg_catalog.cos(pg_catalog.radians(loc.latitude::double precision))
          * pg_catalog.cos(pg_catalog.radians(loc.longitude::double precision - v.longitude))
        ))
      ) as distance_km
    from public.post_locations loc
    join public.posts post on post.id = loc.post_id
    cross join viewer v
    where p_latitude between -90 and 90
      and p_longitude between -180 and 180
      and post.visibility = 'public'
      and post.content_type <> 'product'
      and loc.latitude between v.latitude - (v.radius_km / 110.0)
                            and v.latitude + (v.radius_km / 110.0)
      and loc.longitude between
        v.longitude - least(180.0, v.radius_km / (110.0 * greatest(pg_catalog.abs(pg_catalog.cos(pg_catalog.radians(v.latitude))), 0.01)))
        and v.longitude + least(180.0, v.radius_km / (110.0 * greatest(pg_catalog.abs(pg_catalog.cos(pg_catalog.radians(v.latitude))), 0.01)))
  )
  select c.post_id
  from candidates c
  cross join viewer v
  where c.distance_km <= v.radius_km
  order by c.distance_km asc, c.created_at desc, c.post_id
  limit (select result_limit from viewer)
  offset (select result_offset from viewer);
$$;

revoke all on function public.fetch_nearby_post_ids(double precision, double precision, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.fetch_nearby_post_ids(double precision, double precision, integer, integer, integer) to anon, authenticated;


create or replace function public.remove_nearby_post_location(p_post_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'AUTHENTICATION_REQUIRED';
  end if;

  delete from public.post_locations loc
  using public.posts post
  where loc.post_id = p_post_id
    and post.id = loc.post_id
    and loc.author_id = auth.uid()
    and post.author_id = auth.uid();

  return found;
end;
$$;

revoke all on function public.remove_nearby_post_location(uuid) from public, anon, authenticated;
grant execute on function public.remove_nearby_post_location(uuid) to authenticated;
