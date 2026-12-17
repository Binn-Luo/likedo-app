grant select on table public.comments to anon;

create policy "anon_read_comments_on_public_posts"
on public.comments
for select
to anon
using (
  exists (
    select 1
    from public.posts p
    where p.id = comments.post_id
      and p.visibility = 'public'
  )
);