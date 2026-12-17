
create table public.content_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('post','comment','user')),
  target_id uuid not null,
  reason_code text not null check (reason_code in (
    'spam','harassment','hate','sexual_content','violence','scam',
    'copyright','misinformation','self_harm','other'
  )),
  details text,
  status text not null default 'pending'
    check (status in ('pending','in_review','actioned','dismissed')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  unique (reporter_id, target_type, target_id)
);
create index content_reports_status_created_idx on public.content_reports (status, created_at desc);
create index content_reports_target_idx on public.content_reports (target_type, target_id);
alter table public.content_reports enable row level security;
grant select, insert on public.content_reports to authenticated;
revoke update, delete, truncate, references, trigger on public.content_reports from anon, authenticated, public;
grant all on public.content_reports to service_role;
create policy "reporters read own reports" on public.content_reports for select to authenticated
using (reporter_id = (select auth.uid()));
create policy "users submit reports for existing visible targets" on public.content_reports for insert to authenticated
with check (
  reporter_id = (select auth.uid())
  and (
    (target_type = 'post' and exists (
      select 1 from public.posts p where p.id = target_id
      and (p.visibility = 'public' or p.author_id = (select auth.uid())
        or (p.visibility = 'followers' and exists (
          select 1 from public.follows f where f.follower_id = (select auth.uid()) and f.following_id = p.author_id
        )))
    ))
    or (target_type = 'comment' and exists (
      select 1 from public.comments c join public.posts p on p.id = c.post_id
      where c.id = target_id
      and (p.visibility = 'public' or p.author_id = (select auth.uid())
        or (p.visibility = 'followers' and exists (
          select 1 from public.follows f where f.follower_id = (select auth.uid()) and f.following_id = p.author_id
        )))
    ))
    or (target_type = 'user' and target_id <> (select auth.uid())
      and exists (select 1 from public.profiles pr where pr.id = target_id))
  )
);

create table public.moderation_actions (
  id uuid primary key default gen_random_uuid(),
  target_type text not null check (target_type in ('user','post','comment')),
  target_id uuid not null,
  action_type text not null check (action_type in (
    'warning','content_removed','comment_removed','mute','suspend','ban','restore'
  )),
  reason_code text not null,
  reason_details text,
  starts_at timestamptz,
  ends_at timestamptz,
  issued_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index moderation_actions_target_created_idx on public.moderation_actions (target_type, target_id, created_at desc);
create index moderation_actions_target_expiry_idx on public.moderation_actions (target_type, target_id, ends_at);
alter table public.moderation_actions enable row level security;
revoke all on public.moderation_actions from anon, authenticated, public;
grant all on public.moderation_actions to service_role;

create table public.moderation_appeals (
  id uuid primary key default gen_random_uuid(),
  action_id uuid not null references public.moderation_actions(id) on delete cascade,
  appellant_id uuid not null references public.profiles(id) on delete cascade,
  appeal_text text not null check (char_length(btrim(appeal_text)) between 10 and 5000),
  status text not null default 'pending'
    check (status in ('pending','in_review','accepted','rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  unique (action_id, appellant_id)
);
create index moderation_appeals_status_created_idx on public.moderation_appeals (status, created_at desc);
alter table public.moderation_appeals enable row level security;
grant select, insert on public.moderation_appeals to authenticated;
revoke update, delete, truncate, references, trigger on public.moderation_appeals from anon, authenticated, public;
grant all on public.moderation_appeals to service_role;
create policy "appellants read own appeals" on public.moderation_appeals for select to authenticated
using (appellant_id = (select auth.uid()));
create policy "users appeal moderation actions against their content or account" on public.moderation_appeals for insert to authenticated
with check (
  appellant_id = (select auth.uid())
  and exists (
    select 1 from public.moderation_actions ma
    where ma.id = action_id
    and (
      (ma.target_type = 'user' and ma.target_id = (select auth.uid()))
      or (ma.target_type = 'post' and exists (
        select 1 from public.posts p where p.id = ma.target_id and p.author_id = (select auth.uid())
      ))
      or (ma.target_type = 'comment' and exists (
        select 1 from public.comments c where c.id = ma.target_id and c.user_id = (select auth.uid())
      ))
    )
  )
);

create table public.moderation_review_queue (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null unique references public.content_reports(id) on delete cascade,
  priority smallint not null default 0 check (priority between 0 and 100),
  status text not null default 'new'
    check (status in ('new','in_review','actioned','dismissed')),
  assigned_to uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index moderation_review_queue_status_priority_idx on public.moderation_review_queue (status, priority desc, created_at);
create index moderation_review_queue_assignee_idx on public.moderation_review_queue (assigned_to, status);
alter table public.moderation_review_queue enable row level security;
revoke all on public.moderation_review_queue from anon, authenticated, public;
grant all on public.moderation_review_queue to service_role;

create or replace function public.enqueue_content_report()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.moderation_review_queue (report_id) values (new.id)
  on conflict (report_id) do nothing;
  return new;
end;
$$;
revoke all on function public.enqueue_content_report() from public, anon, authenticated;
create trigger content_report_enqueue after insert on public.content_reports
for each row execute function public.enqueue_content_report();
