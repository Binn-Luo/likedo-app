-- Service-only, idempotent Airwallex refund webhook application.
-- This migration adds state/ledger support only; it does not deploy or enable provider refunds.

alter table public.refund_records
  add column if not exists provider text,
  add column if not exists provider_status text,
  add column if not exists last_provider_occurred_at timestamptz;

-- Backfill the provider for refunds that already have a provider refund ID.
update public.refund_records rr
set provider = pt.provider
from public.payment_transactions pt
where rr.payment_transaction_id = pt.id
  and rr.provider is null
  and rr.provider_refund_id is not null;

alter table public.refund_records
  drop constraint if exists refund_records_refund_status_check;

alter table public.refund_records
  add constraint refund_records_refund_status_check
  check (refund_status in (
    'requested','approved','processing','succeeded','rejected','failed','needs_review'
  ));

create unique index if not exists refund_records_provider_reference_uidx
  on public.refund_records(provider, provider_refund_id)
  where provider is not null and provider_refund_id is not null;

create table if not exists public.refund_provider_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null check (length(btrim(provider)) between 1 and 80),
  provider_event_id text not null check (length(btrim(provider_event_id)) between 1 and 255),
  provider_refund_id text not null check (length(btrim(provider_refund_id)) between 1 and 255),
  provider_payment_id text not null check (length(btrim(provider_payment_id)) between 1 and 255),
  refund_record_id uuid references public.refund_records(id) on delete restrict,
  payment_transaction_id uuid references public.payment_transactions(id) on delete restrict,
  event_type text not null check (length(btrim(event_type)) between 1 and 120),
  provider_status text not null check (provider_status in ('RECEIVED','ACCEPTED','SETTLED','FAILED')),
  amount numeric not null check (amount > 0),
  currency character(3) not null check (currency ~ '^[A-Z]{3}$'),
  payload_sha256 text not null check (payload_sha256 ~ '^[0-9a-f]{64}$'),
  provider_occurred_at timestamptz not null,
  processing_result text not null check (processing_result in (
    'applied','duplicate','stale','unmatched_refund','mismatch_review','unapproved_review','terminal_conflict_review'
  )),
  received_at timestamptz not null default now(),
  unique (provider, provider_event_id)
);

create index if not exists refund_provider_events_refund_idx
  on public.refund_provider_events(refund_record_id, received_at desc);

alter table public.refund_provider_events enable row level security;
revoke all on public.refund_provider_events from public, anon, authenticated;
grant select, insert, update on public.refund_provider_events to service_role;
grant select, insert, update on public.refund_records to service_role;

create or replace function public.apply_verified_refund_provider_event(
  p_provider text,
  p_provider_event_id text,
  p_provider_refund_id text,
  p_provider_payment_id text,
  p_event_type text,
  p_provider_status text,
  p_amount numeric,
  p_currency text,
  p_payload_sha256 text,
  p_provider_occurred_at timestamptz
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payment public.payment_transactions%rowtype;
  v_refund public.refund_records%rowtype;
  v_existing public.refund_provider_events%rowtype;
  v_event_id uuid;
  v_result text;
  v_target text;
  v_payment_matches boolean;
  v_money_matches boolean;
begin
  if p_provider is null or length(btrim(p_provider)) not between 1 and 80
     or p_provider_event_id is null or length(btrim(p_provider_event_id)) not between 1 and 255
     or p_provider_refund_id is null or length(btrim(p_provider_refund_id)) not between 1 and 255
     or p_provider_payment_id is null or length(btrim(p_provider_payment_id)) not between 1 and 255
     or p_event_type is null or length(btrim(p_event_type)) not between 1 and 120
     or p_provider_status is null or p_provider_status not in ('RECEIVED','ACCEPTED','SETTLED','FAILED')
     or p_amount is null or p_amount <= 0
     or p_currency is null or upper(btrim(p_currency)) !~ '^[A-Z]{3}$'
     or p_payload_sha256 is null or p_payload_sha256 !~ '^[0-9a-f]{64}$'
     or p_provider_occurred_at is null then
    raise exception 'INVALID_VERIFIED_REFUND_EVENT' using errcode = '22023';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(btrim(p_provider) || ':refund-event:' || btrim(p_provider_event_id), 0)
  );

  select * into v_existing
  from public.refund_provider_events
  where provider = btrim(p_provider)
    and provider_event_id = btrim(p_provider_event_id);
  if found then
    if v_existing.payload_sha256 <> p_payload_sha256
       or v_existing.provider_refund_id <> btrim(p_provider_refund_id)
       or v_existing.provider_payment_id <> btrim(p_provider_payment_id) then
      raise exception 'REFUND_EVENT_IDEMPOTENCY_CONFLICT' using errcode = '23505';
    end if;
    return pg_catalog.jsonb_build_object(
      'duplicate', true,
      'processing_result', v_existing.processing_result,
      'refund_record_id', v_existing.refund_record_id
    );
  end if;

  -- Match the payment webhook lock order: payment transaction before dependent rows.
  select * into v_payment
  from public.payment_transactions
  where provider = btrim(p_provider)
    and provider_payment_id = btrim(p_provider_payment_id)
  for update;

  if not found then
    raise exception 'REFUND_PAYMENT_TRANSACTION_NOT_FOUND' using errcode = 'P0002';
  end if;

  select * into v_refund
  from public.refund_records
  where provider = btrim(p_provider)
    and provider_refund_id = btrim(p_provider_refund_id)
  for update;

  if not found then
    v_result := 'unmatched_refund';
    insert into public.refund_provider_events (
      provider, provider_event_id, provider_refund_id, provider_payment_id,
      payment_transaction_id, event_type, provider_status, amount, currency,
      payload_sha256, provider_occurred_at, processing_result
    ) values (
      btrim(p_provider), btrim(p_provider_event_id), btrim(p_provider_refund_id),
      btrim(p_provider_payment_id), v_payment.id, btrim(p_event_type),
      p_provider_status, p_amount, upper(btrim(p_currency)),
      p_payload_sha256, p_provider_occurred_at, v_result
    ) returning id into v_event_id;

    return pg_catalog.jsonb_build_object(
      'duplicate', false, 'needs_review', true,
      'reason', 'REFUND_PROVIDER_REFERENCE_NOT_LINKED',
      'event_id', v_event_id
    );
  end if;

  v_payment_matches := v_refund.payment_transaction_id = v_payment.id;
  v_money_matches := v_refund.amount = p_amount
    and upper(btrim(v_refund.currency::text)) = upper(btrim(p_currency));

  if not v_payment_matches or not v_money_matches then
    v_result := 'mismatch_review';
    update public.refund_records
    set refund_status = 'needs_review',
        provider_status = p_provider_status,
        updated_at = now()
    where id = v_refund.id;

    insert into public.refund_provider_events (
      provider, provider_event_id, provider_refund_id, provider_payment_id,
      refund_record_id, payment_transaction_id, event_type, provider_status,
      amount, currency, payload_sha256, provider_occurred_at, processing_result
    ) values (
      btrim(p_provider), btrim(p_provider_event_id), btrim(p_provider_refund_id),
      btrim(p_provider_payment_id), v_refund.id, v_payment.id, btrim(p_event_type),
      p_provider_status, p_amount, upper(btrim(p_currency)), p_payload_sha256,
      p_provider_occurred_at, v_result
    ) returning id into v_event_id;

    return pg_catalog.jsonb_build_object(
      'duplicate', false, 'needs_review', true,
      'reason', 'REFUND_PAYMENT_OR_AMOUNT_MISMATCH',
      'event_id', v_event_id, 'refund_record_id', v_refund.id
    );
  end if;

  if v_refund.last_provider_occurred_at is not null
     and p_provider_occurred_at < v_refund.last_provider_occurred_at then
    v_result := 'stale';
  else
    v_target := case
      when p_provider_status in ('RECEIVED','ACCEPTED') then 'processing'
      when p_provider_status = 'SETTLED' then 'succeeded'
      when p_provider_status = 'FAILED' then 'failed'
    end;

    if v_refund.refund_status in ('requested','rejected','needs_review') then
      v_result := 'unapproved_review';
      update public.refund_records
      set refund_status = 'needs_review',
          provider_status = p_provider_status,
          last_provider_occurred_at = p_provider_occurred_at,
          updated_at = now()
      where id = v_refund.id;
    elsif v_refund.refund_status in ('succeeded','failed') then
      if v_refund.refund_status = v_target then
        v_result := 'duplicate';
        update public.refund_records
        set last_provider_occurred_at = greatest(
              coalesce(last_provider_occurred_at, p_provider_occurred_at),
              p_provider_occurred_at
            ),
            updated_at = now()
        where id = v_refund.id;
      else
        v_result := 'terminal_conflict_review';
        update public.refund_records
        set refund_status = 'needs_review',
            provider_status = p_provider_status,
            last_provider_occurred_at = p_provider_occurred_at,
            updated_at = now()
        where id = v_refund.id;
      end if;
    else
      v_result := case
        when v_refund.refund_status = v_target then 'duplicate'
        else 'applied'
      end;
      update public.refund_records
      set refund_status = v_target,
          provider_status = case
            when provider_status = 'SETTLED' then provider_status
            when provider_status = 'FAILED' then provider_status
            when provider_status = 'ACCEPTED' and p_provider_status = 'RECEIVED' then provider_status
            else p_provider_status
          end,
          last_provider_occurred_at = p_provider_occurred_at,
          updated_at = now()
      where id = v_refund.id;
    end if;
  end if;

  insert into public.refund_provider_events (
    provider, provider_event_id, provider_refund_id, provider_payment_id,
    refund_record_id, payment_transaction_id, event_type, provider_status,
    amount, currency, payload_sha256, provider_occurred_at, processing_result
  ) values (
    btrim(p_provider), btrim(p_provider_event_id), btrim(p_provider_refund_id),
    btrim(p_provider_payment_id), v_refund.id, v_payment.id, btrim(p_event_type),
    p_provider_status, p_amount, upper(btrim(p_currency)), p_payload_sha256,
    p_provider_occurred_at, v_result
  ) returning id into v_event_id;

  return pg_catalog.jsonb_build_object(
    'duplicate', false,
    'needs_review', v_result in ('unapproved_review','terminal_conflict_review','mismatch_review'),
    'processing_result', v_result,
    'event_id', v_event_id,
    'refund_record_id', v_refund.id,
    'refund_status', case
      when v_result in ('unapproved_review','terminal_conflict_review','mismatch_review') then 'needs_review'
      when v_result = 'stale' then v_refund.refund_status
      else v_target
    end
  );
end;
$$;

revoke all on function public.apply_verified_refund_provider_event(
  text,text,text,text,text,text,numeric,text,text,timestamptz
) from public, anon, authenticated;
grant execute on function public.apply_verified_refund_provider_event(
  text,text,text,text,text,text,numeric,text,text,timestamptz
) to service_role;

comment on table public.refund_provider_events is
  'Minimal idempotent provider refund event ledger. Stores hashes and identifiers, never raw webhook payloads.';
comment on function public.apply_verified_refund_provider_event(
  text,text,text,text,text,text,numeric,text,text,timestamptz
) is
  'Applies a refund webhook only after signature/account validation. Requires exact provider refund, payment, amount and currency matches; routes anomalies to manual review.';
