-- Durable, service-only retry queue for Airwallex PaymentIntent reconciliation.
-- Scheduling is configured separately through Supabase Vault + pg_cron; no
-- credentials or production jobs are created by applying this migration.

create table if not exists public.payment_reconciliation_jobs (
  id uuid primary key default gen_random_uuid(),
  provider text not null check (provider = 'airwallex'),
  payment_transaction_id uuid not null references public.payment_transactions(id) on delete restrict,
  status text not null default 'queued'
    check (status in ('queued','processing','retryable','completed','needs_review','dead_letter')),
  source_reason text not null check (source_reason ~ '^[A-Z0-9_]{1,80}$'),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  max_attempts integer not null default 8 check (max_attempts between 1 and 12),
  next_attempt_at timestamptz not null default now(),
  locked_by text,
  locked_until timestamptz,
  last_error_code text check (last_error_code is null or last_error_code ~ '^[A-Z0-9_]{1,100}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz,
  check ((status = 'processing') = (locked_by is not null and locked_until is not null))
);

create unique index if not exists payment_reconciliation_jobs_one_open_per_transaction
  on public.payment_reconciliation_jobs(payment_transaction_id)
  where status in ('queued','processing','retryable');
create index if not exists payment_reconciliation_jobs_due_idx
  on public.payment_reconciliation_jobs(next_attempt_at, created_at)
  where status in ('queued','retryable');

create table if not exists public.payment_reconciliation_job_events (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.payment_reconciliation_jobs(id) on delete restrict,
  attempt_number integer not null check (attempt_number >= 0),
  outcome text not null check (outcome in ('claimed','completed','retryable','needs_review','dead_letter')),
  error_code text check (error_code is null or error_code ~ '^[A-Z0-9_]{1,100}$'),
  created_at timestamptz not null default now()
);
create index if not exists payment_reconciliation_job_events_job_idx
  on public.payment_reconciliation_job_events(job_id, created_at desc);

alter table public.payment_reconciliation_jobs enable row level security;
alter table public.payment_reconciliation_job_events enable row level security;
revoke all on public.payment_reconciliation_jobs, public.payment_reconciliation_job_events
  from public, anon, authenticated;
grant select, insert, update on public.payment_reconciliation_jobs to service_role;
grant select, insert on public.payment_reconciliation_job_events to service_role;

create or replace function public.enqueue_airwallex_reconciliation_job(
  p_payment_transaction_id uuid,
  p_source_reason text default 'PAYMENT_STATE_DRIFT'
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if p_payment_transaction_id is null
     or p_source_reason is null
     or p_source_reason !~ '^[A-Z0-9_]{1,80}$' then
    raise exception 'INVALID_RECONCILIATION_JOB_REQUEST' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.payment_transactions
    where id = p_payment_transaction_id and provider = 'airwallex'
  ) then
    raise exception 'AIRWALLEX_PAYMENT_TRANSACTION_NOT_FOUND' using errcode = 'P0002';
  end if;

  insert into public.payment_reconciliation_jobs(
    provider, payment_transaction_id, source_reason
  ) values ('airwallex', p_payment_transaction_id, p_source_reason)
  on conflict (payment_transaction_id)
    where status in ('queued','processing','retryable')
  do update set updated_at = now()
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.enqueue_airwallex_reconciliation_candidates(
  p_limit integer default 100
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_inserted integer := 0;
begin
  if p_limit is null or p_limit not between 1 and 500 then
    raise exception 'INVALID_RECONCILIATION_SCAN_LIMIT' using errcode = '22023';
  end if;

  with candidates as (
    select
      t.id as payment_transaction_id,
      case
        when pi.id is null then 'PAYMENT_INTENT_REFERENCE_MISSING'
        when pi.status is distinct from t.payment_status then 'PAYMENT_STATE_DRIFT'
        else 'PENDING_PAYMENT_RECHECK'
      end as source_reason
    from public.payment_transactions t
    left join public.payment_intents pi on pi.payment_transaction_id = t.id
    where t.provider = 'airwallex'
      and not exists (
        select 1 from public.payment_reconciliation_jobs prior
        where prior.payment_transaction_id = t.id
          and (prior.status in ('needs_review','dead_letter')
            or (prior.status = 'completed' and prior.updated_at > now() - interval '5 minutes'))
      )
      and (
        pi.id is null
        or pi.status is distinct from t.payment_status
        or (
          t.payment_status in ('created','requires_action','processing')
          and t.updated_at <= now() - interval '5 minutes'
        )
      )
    order by t.updated_at asc
    limit p_limit
  )
  insert into public.payment_reconciliation_jobs(
    provider,payment_transaction_id,source_reason
  )
  select 'airwallex',payment_transaction_id,source_reason from candidates
  on conflict (payment_transaction_id)
    where status in ('queued','processing','retryable')
  do nothing;

  get diagnostics v_inserted = row_count;
  return v_inserted;
end;
$$;

create or replace function public.claim_airwallex_reconciliation_jobs(
  p_worker_id text,
  p_limit integer default 10,
  p_lease_seconds integer default 180
)
returns table(job_id uuid, payment_transaction_id uuid, attempt_count integer)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_worker_id is null or length(btrim(p_worker_id)) not between 8 and 120
     or p_limit is null or p_limit not between 1 and 25
     or p_lease_seconds is null or p_lease_seconds not between 30 and 600 then
    raise exception 'INVALID_RECONCILIATION_WORKER_CLAIM' using errcode = '22023';
  end if;

  with expired as (
    update public.payment_reconciliation_jobs j
    set status = case when j.attempt_count >= j.max_attempts then 'dead_letter' else 'retryable' end,
        locked_by = null,
        locked_until = null,
        next_attempt_at = now() + interval '30 seconds',
        last_error_code = 'WORKER_LEASE_EXPIRED',
        updated_at = now()
    where j.status = 'processing' and j.locked_until <= now()
    returning j.id,j.attempt_count,j.status
  )
  insert into public.payment_reconciliation_job_events(job_id,attempt_number,outcome,error_code)
  select expired.id,expired.attempt_count,expired.status,'WORKER_LEASE_EXPIRED' from expired;

  return query
  with candidates as (
    select j.id
    from public.payment_reconciliation_jobs j
    where j.status in ('queued','retryable')
      and j.next_attempt_at <= now()
      and j.attempt_count < j.max_attempts
    order by j.next_attempt_at, j.created_at
    for update skip locked
    limit p_limit
  ), claimed as (
    update public.payment_reconciliation_jobs j
    set status = 'processing',
        attempt_count = j.attempt_count + 1,
        locked_by = p_worker_id,
        locked_until = now() + make_interval(secs => p_lease_seconds),
        updated_at = now()
    from candidates c
    where j.id = c.id
    returning j.id, j.payment_transaction_id, j.attempt_count
  )
  select claimed.id, claimed.payment_transaction_id, claimed.attempt_count from claimed;

  insert into public.payment_reconciliation_job_events(job_id,attempt_number,outcome)
  select j.id,j.attempt_count,'claimed'
  from public.payment_reconciliation_jobs j
  where j.status='processing' and j.locked_by=p_worker_id
    and j.updated_at >= now() - interval '2 seconds';
end;
$$;

create or replace function public.finish_airwallex_reconciliation_job(
  p_job_id uuid,
  p_worker_id text,
  p_outcome text,
  p_error_code text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_job public.payment_reconciliation_jobs%rowtype;
  v_status text;
  v_next_attempt timestamptz;
begin
  if p_job_id is null or p_worker_id is null or p_outcome is null
     or p_outcome not in ('completed','retryable','needs_review')
     or (p_error_code is not null and p_error_code !~ '^[A-Z0-9_]{1,100}$') then
    raise exception 'INVALID_RECONCILIATION_JOB_FINISH' using errcode = '22023';
  end if;

  select * into v_job
  from public.payment_reconciliation_jobs
  where id=p_job_id and status='processing'
    and locked_by=p_worker_id and locked_until > now()
  for update;
  if not found then
    raise exception 'RECONCILIATION_JOB_LEASE_NOT_OWNED' using errcode = '40001';
  end if;

  if p_outcome='completed' then
    v_status := 'completed';
    v_next_attempt := null;
  elsif p_outcome='needs_review' then
    v_status := 'needs_review';
    v_next_attempt := null;
  elsif v_job.attempt_count >= v_job.max_attempts then
    v_status := 'dead_letter';
    v_next_attempt := null;
  else
    v_status := 'retryable';
    v_next_attempt := now() + make_interval(
      secs => least(3600, 30 * (2 ^ greatest(v_job.attempt_count - 1, 0))::integer)
    );
  end if;

  update public.payment_reconciliation_jobs
  set status=v_status, next_attempt_at=coalesce(v_next_attempt,next_attempt_at),
      locked_by=null, locked_until=null, last_error_code=p_error_code,
      completed_at=case when v_status='completed' then now() else completed_at end,
      updated_at=now()
  where id=p_job_id;

  insert into public.payment_reconciliation_job_events(job_id,attempt_number,outcome,error_code)
  values (p_job_id,v_job.attempt_count,v_status,p_error_code);

  return jsonb_build_object(
    'job_id',p_job_id,'status',v_status,'attempt_count',v_job.attempt_count,
    'next_attempt_at',v_next_attempt
  );
end;
$$;

revoke all on function public.enqueue_airwallex_reconciliation_job(uuid,text)
  from public, anon, authenticated;
revoke all on function public.enqueue_airwallex_reconciliation_candidates(integer)
  from public, anon, authenticated;
revoke all on function public.claim_airwallex_reconciliation_jobs(text,integer,integer)
  from public, anon, authenticated;
revoke all on function public.finish_airwallex_reconciliation_job(uuid,text,text,text)
  from public, anon, authenticated;
grant execute on function public.enqueue_airwallex_reconciliation_job(uuid,text) to service_role;
grant execute on function public.enqueue_airwallex_reconciliation_candidates(integer) to service_role;
grant execute on function public.claim_airwallex_reconciliation_jobs(text,integer,integer) to service_role;
grant execute on function public.finish_airwallex_reconciliation_job(uuid,text,text,text) to service_role;

comment on table public.payment_reconciliation_jobs is
  'Service-only bounded retry queue for Airwallex PaymentIntent reconciliation. Jobs contain only local transaction references and sanitized reason codes.';
