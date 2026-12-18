do $$
declare
  post_has_category boolean;
  draft_has_category boolean;
  post_check_exists boolean;
  draft_check_exists boolean;
begin
  select exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'posts' and column_name = 'category'
  ) into post_has_category;
  select exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'post_drafts' and column_name = 'category'
  ) into draft_has_category;
  select exists (
    select 1 from pg_constraint
    where conrelid = 'public.posts'::regclass and conname = 'posts_category_check'
  ) into post_check_exists;
  select exists (
    select 1 from pg_constraint
    where conrelid = 'public.post_drafts'::regclass and conname = 'post_drafts_category_check'
  ) into draft_check_exists;

  if not post_has_category or not draft_has_category
     or not post_check_exists or not draft_check_exists then
    raise exception 'CONTENT_CATEGORY_SCHEMA_INCOMPLETE';
  end if;
end;
$$;
