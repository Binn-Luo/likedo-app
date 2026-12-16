create table if not exists public.post_collections (
  post_id uuid primary key references public.posts(id) on delete cascade,
  owner_id uuid not null references public.profiles(id) on delete cascade,
  collection_type text not null check (collection_type in ('works', 'videos')),
  cover_post_id uuid references public.posts(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists post_collections_owner_updated_idx
  on public.post_collections(owner_id, updated_at desc);

create table if not exists public.post_collection_items (
  collection_id uuid not null references public.post_collections(post_id) on delete cascade,
  item_post_id uuid not null references public.posts(id) on delete cascade,
  sort_order integer not null check (sort_order >= 0),
  created_at timestamptz not null default now(),
  primary key (collection_id, item_post_id),
  unique (collection_id, sort_order),
  check (collection_id <> item_post_id)
);

create index if not exists post_collection_items_item_idx
  on public.post_collection_items(item_post_id);

alter table public.post_collections enable row level security;
alter table public.post_collection_items enable row level security;

drop policy if exists "visible post collections are readable" on public.post_collections;
create policy "visible post collections are readable"
  on public.post_collections for select to anon, authenticated
  using (exists (
    select 1 from public.posts p
    where p.id = post_id and (
      p.visibility = 'public'
      or p.author_id = (select auth.uid())
      or (p.visibility = 'followers' and exists (
        select 1 from public.follows f
        where f.follower_id = (select auth.uid())
          and f.following_id = p.author_id
      ))
    )
  ));

drop policy if exists "owners manage post collections" on public.post_collections;
create policy "owners manage post collections"
  on public.post_collections for all to authenticated
  using (owner_id = (select auth.uid()))
  with check (
    owner_id = (select auth.uid())
    and exists (
      select 1 from public.posts p
      where p.id = post_id and p.author_id = (select auth.uid())
        and p.content_type = 'collection'
    )
    and (
      cover_post_id is null
      or exists (
        select 1 from public.post_collection_items i
        where i.collection_id = post_id and i.item_post_id = cover_post_id
      )
    )
    and not exists (
      select 1
      from public.post_collection_items i
      join public.posts ip on ip.id = i.item_post_id
      join public.posts cp on cp.id = post_id
      where i.collection_id = post_id
        and (
          (collection_type = 'videos' and ip.content_type not in ('video', 'short_video'))
          or (collection_type = 'works' and ip.content_type not in ('video', 'short_video', 'image_text', 'text', 'live', 'product'))
          or (cp.visibility = 'public' and ip.visibility <> 'public')
          or (cp.visibility = 'followers' and ip.visibility = 'private')
        )
    )
  );

drop policy if exists "visible collection items are readable" on public.post_collection_items;
create policy "visible collection items are readable"
  on public.post_collection_items for select to anon, authenticated
  using (
    exists (
      select 1
      from public.post_collections c
      join public.posts cp on cp.id = c.post_id
      join public.posts ip on ip.id = item_post_id
      where c.post_id = collection_id
        and (
          cp.visibility = 'public'
          or cp.author_id = (select auth.uid())
          or (cp.visibility = 'followers' and exists (
            select 1 from public.follows f
            where f.follower_id = (select auth.uid())
              and f.following_id = cp.author_id
          ))
        )
        and (
          ip.visibility = 'public'
          or ip.author_id = (select auth.uid())
          or (ip.visibility = 'followers' and exists (
            select 1 from public.follows f
            where f.follower_id = (select auth.uid())
              and f.following_id = ip.author_id
          ))
        )
    )
  );

drop policy if exists "owners manage collection items" on public.post_collection_items;
create policy "owners manage collection items"
  on public.post_collection_items for all to authenticated
  using (exists (
    select 1 from public.post_collections c
    where c.post_id = collection_id and c.owner_id = (select auth.uid())
  ))
  with check (
    exists (
      select 1 from public.post_collections c
      join public.posts cp on cp.id = c.post_id
      join public.posts ip on ip.id = item_post_id
      where c.post_id = collection_id
        and c.owner_id = (select auth.uid())
        and ip.author_id = (select auth.uid())
        and (
          (c.collection_type = 'videos' and ip.content_type in ('video', 'short_video'))
          or (c.collection_type = 'works' and ip.content_type in ('video', 'short_video', 'image_text', 'text', 'live', 'product'))
        )
        and (
          cp.visibility = 'private'
          or (cp.visibility = 'followers' and ip.visibility in ('public', 'followers'))
          or (cp.visibility = 'public' and ip.visibility = 'public')
        )
    )
  );

revoke all on public.post_collections, public.post_collection_items from anon, authenticated;
grant select on public.post_collections, public.post_collection_items to anon, authenticated;
grant insert, update, delete on public.post_collections, public.post_collection_items to authenticated;

create or replace function public.save_post_collection(
  p_collection_id uuid,
  p_title text,
  p_description text,
  p_visibility text,
  p_collection_type text,
  p_item_ids uuid[],
  p_cover_post_id uuid default null
) returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_collection_id uuid := p_collection_id;
  v_count integer;
  v_valid_count integer;
begin
  if v_user_id is null then
    raise exception 'AUTH_REQUIRED';
  end if;
  if coalesce(length(trim(p_title)), 0) = 0 or length(trim(p_title)) > 80 then
    raise exception 'INVALID_COLLECTION_TITLE';
  end if;
  if p_visibility is null or p_visibility not in ('public', 'followers', 'private') then
    raise exception 'INVALID_VISIBILITY';
  end if;
  if p_collection_type is null or p_collection_type not in ('works', 'videos') then
    raise exception 'INVALID_COLLECTION_TYPE';
  end if;
  if p_item_ids is null or cardinality(p_item_ids) < 1 or cardinality(p_item_ids) > 50 then
    raise exception 'COLLECTION_ITEM_COUNT_INVALID';
  end if;

  select count(distinct item_id), count(*)
    into v_count, v_valid_count
  from unnest(p_item_ids) as items(item_id);
  if v_count <> cardinality(p_item_ids) then
    raise exception 'DUPLICATE_COLLECTION_ITEMS';
  end if;

  select count(*) into v_valid_count
  from public.posts p
  where p.id = any(p_item_ids)
    and p.author_id = v_user_id
    and (
      (p_collection_type = 'videos' and p.content_type in ('video', 'short_video'))
      or (p_collection_type = 'works' and p.content_type in ('video', 'short_video', 'image_text', 'text', 'live', 'product'))
    )
    and (
      (p_visibility = 'private')
      or (p_visibility = 'followers' and p.visibility in ('public', 'followers'))
      or (p_visibility = 'public' and p.visibility = 'public')
    );
  if v_valid_count <> cardinality(p_item_ids) then
    raise exception 'COLLECTION_ITEMS_INVALID_OR_NOT_OWNED';
  end if;
  if p_cover_post_id is not null and not (p_cover_post_id = any(p_item_ids)) then
    raise exception 'COLLECTION_COVER_MUST_BE_ITEM';
  end if;

  if v_collection_id is null then
    insert into public.posts(author_id, content_type, title, description, media_url, visibility)
    values (v_user_id, 'collection', trim(p_title), nullif(trim(coalesce(p_description, '')), ''), null, p_visibility)
    returning id into v_collection_id;

    insert into public.post_collections(post_id, owner_id, collection_type, cover_post_id)
    values (v_collection_id, v_user_id, p_collection_type, null);
  else
    perform 1 from public.posts
    where id = v_collection_id and author_id = v_user_id and content_type = 'collection'
    for update;
    if not found then
      raise exception 'COLLECTION_NOT_FOUND_OR_NOT_OWNED';
    end if;

    update public.posts
    set title = trim(p_title),
        description = nullif(trim(coalesce(p_description, '')), ''),
        visibility = p_visibility,
        updated_at = now()
    where id = v_collection_id;

    delete from public.post_collection_items where collection_id = v_collection_id;

    update public.post_collections
    set collection_type = p_collection_type,
        cover_post_id = null,
        updated_at = now()
    where post_id = v_collection_id and owner_id = v_user_id;
    if not found then
      raise exception 'COLLECTION_METADATA_MISSING';
    end if;
  end if;

  insert into public.post_collection_items(collection_id, item_post_id, sort_order)
  select v_collection_id, item_id, ordinality - 1
  from unnest(p_item_ids) with ordinality as entries(item_id, ordinality);

  update public.post_collections
  set cover_post_id = coalesce(p_cover_post_id, p_item_ids[1]),
      updated_at = now()
  where post_id = v_collection_id and owner_id = v_user_id;

  return v_collection_id;
end;
$$;

revoke all on function public.save_post_collection(uuid, text, text, text, text, uuid[], uuid) from public, anon;
grant execute on function public.save_post_collection(uuid, text, text, text, text, uuid[], uuid) to authenticated;
