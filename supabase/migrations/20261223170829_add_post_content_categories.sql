-- Add a stable, optional taxonomy to published posts and saved drafts.
-- This is a forward-only migration; do not replay the historical migration chain.

alter table public.posts
  add column if not exists category text;

alter table public.post_drafts
  add column if not exists category text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.posts'::regclass
      and conname = 'posts_category_check'
  ) then
    alter table public.posts
      add constraint posts_category_check
      check (category is null or category in (
        'learning', 'music', 'movies', 'variety', 'short_drama', 'gaming',
        'image_text', 'short_video', 'long_video', 'food', 'travel',
        'technology', 'sports', 'photography'
      ));
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.post_drafts'::regclass
      and conname = 'post_drafts_category_check'
  ) then
    alter table public.post_drafts
      add constraint post_drafts_category_check
      check (category is null or category in (
        'learning', 'music', 'movies', 'variety', 'short_drama', 'gaming',
        'image_text', 'short_video', 'long_video', 'food', 'travel',
        'technology', 'sports', 'photography'
      ));
  end if;
end;
$$;

create index if not exists posts_category_created_at_idx
  on public.posts(category, created_at desc, id desc)
  where category is not null;
