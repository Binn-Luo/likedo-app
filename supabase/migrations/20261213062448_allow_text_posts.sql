
alter table public.posts
  drop constraint posts_content_type_check;

alter table public.posts
  add constraint posts_content_type_check
  check (
    content_type = any (
      array[
        'video',
        'short_video',
        'live',
        'image_text',
        'text',
        'collection',
        'product'
      ]::text[]
    )
  );
