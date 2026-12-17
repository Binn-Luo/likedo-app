
create or replace function public.notify_on_follow()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if new.follower_id <> new.following_id then
    insert into public.notifications (recipient_id, actor_id, kind)
    values (new.following_id, new.follower_id, 'follow');
  end if;
  return new;
end;
$function$;

create or replace function public.notify_on_post_like()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  post_author uuid;
begin
  select p.author_id into post_author
  from public.posts p
  where p.id = new.post_id;

  if post_author is not null and post_author <> new.user_id then
    insert into public.notifications (recipient_id, actor_id, kind, post_id)
    values (post_author, new.user_id, 'like', new.post_id);
  end if;
  return new;
end;
$function$;

create or replace function public.notify_on_comment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  post_author uuid;
  parent_author uuid;
begin
  select p.author_id into post_author
  from public.posts p
  where p.id = new.post_id;

  if post_author is not null and post_author <> new.user_id then
    insert into public.notifications (recipient_id, actor_id, kind, post_id, comment_id)
    values (post_author, new.user_id, 'comment', new.post_id, new.id);
  end if;

  if new.parent_id is not null then
    select c.user_id into parent_author
    from public.comments c
    where c.id = new.parent_id
      and c.post_id = new.post_id;

    if parent_author is not null
       and parent_author <> new.user_id
       and parent_author is distinct from post_author then
      insert into public.notifications (recipient_id, actor_id, kind, post_id, comment_id)
      values (parent_author, new.user_id, 'comment_reply', new.post_id, new.id);
    end if;
  end if;

  return new;
end;
$function$;

revoke all on function public.notify_on_follow() from public, anon, authenticated;
revoke all on function public.notify_on_post_like() from public, anon, authenticated;
revoke all on function public.notify_on_comment() from public, anon, authenticated;

drop trigger if exists notify_followers_on_follow on public.follows;
create trigger notify_followers_on_follow
after insert on public.follows
for each row execute function public.notify_on_follow();

drop trigger if exists notify_post_author_on_like on public.post_likes;
create trigger notify_post_author_on_like
after insert on public.post_likes
for each row execute function public.notify_on_post_like();

drop trigger if exists notify_post_author_on_comment on public.comments;
create trigger notify_post_author_on_comment
after insert on public.comments
for each row execute function public.notify_on_comment();
