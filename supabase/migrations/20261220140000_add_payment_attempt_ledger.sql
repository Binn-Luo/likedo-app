-- Track Airwallex PaymentAttempts independently from the PaymentIntent transaction.
-- One local payment_transactions row represents the PaymentIntent; multiple provider
-- PaymentAttempts may belong to that row as the customer retries with new methods.

create table if not exists public.payment_attempts (
  id uuid primary key default gen_random_uuid(),
  payment_transaction_id uuid not null references public.payment_transactions(id) on delete restrict,
  provider text not null check (length(btrim(provider)) between 1 and 80),
  provider_attempt_id text not null check (length(btrim(provider_attempt_id)) between 1 and 255),
  attempt_number integer not null check (attempt_number > 0),
  status text not null check (status in (
    'received','authentication_redirected','pending_authorization','authorized',
    'capture_requested','settled','paid','authentication_failed',
    'authorization_failed','capture_failed','failed_to_process',
    'risk_declined','cancelled','expired'
  )),
  failure_code text check (failure_code is null or failure_code ~ '^[a-z0-9_]{1,80}$'),
  failure_message text,
  provider_created_at timestamptz,
  last_provider_event_at timestamptz not null,
  last_provider_event_id text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (provider, provider_attempt_id),
  unique (payment_transaction_id, attempt_number),
  check (failure_message is null or length(failure_message) <= 180)
);

create index if not exists payment_attempts_transaction_idx
  on public.payment_attempts(payment_transaction_id, attempt_number desc);

alter table public.payment_attempts enable row level security;
revoke all on public.payment_attempts from public, anon, authenticated;
grant select, insert, update on public.payment_attempts to service_role;

-- Keep the existing global provider event identity ledger. Exactly one of the
-- PaymentIntent result or PaymentAttempt result is populated for each event.
alter table public.payment_provider_events
  alter column resulting_payment_status drop not null,
  add column if not exists resulting_attempt_status text,
  add column if not exists payment_attempt_id uuid
    references public.payment_attempts(id) on delete restrict;

alter table public.payment_provider_events
  drop constraint if exists payment_provider_events_resulting_payment_status_check;

alter table public.payment_provider_events
  add constraint payment_provider_events_resulting_payment_status_check
    check (resulting_payment_status is null or resulting_payment_status in
      ('requires_action','processing','succeeded','failed','cancelled')),
  add constraint payment_provider_events_resulting_attempt_status_check
    check (resulting_attempt_status is null or resulting_attempt_status in (
      'received','authentication_redirected','pending_authorization','authorized',
      'capture_requested','settled','paid','authentication_failed',
      'authorization_failed','capture_failed','failed_to_process',
      'risk_declined','cancelled','expired'
    )),
  add constraint payment_provider_events_exactly_one_result_check
    check (
      (resulting_payment_status is not null and resulting_attempt_status is null
        and payment_attempt_id is null)
      or
      (resulting_payment_status is null and resulting_attempt_status is not null
        and payment_attempt_id is not null)
    );

create index if not exists payment_provider_events_attempt_idx
  on public.payment_provider_events(payment_attempt_id, received_at desc)
  where payment_attempt_id is not null;

create or replace function public.apply_verified_payment_attempt_event(
  p_provider text,
  p_provider_event_id text,
  p_provider_payment_id text,
  p_provider_attempt_id text,
  p_event_type text,
  p_resulting_attempt_status text,
  p_amount numeric,
  p_currency text,
  p_payload_sha256 text,
  p_provider_occurred_at timestamptz,
  p_failure_code text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payment public.payment_transactions%rowtype;
  v_attempt public.payment_attempts%rowtype;
  v_existing public.payment_provider_events%rowtype;
  v_event_id uuid;
  v_attempt_id uuid;
  v_attempt_number integer;
  v_is_new boolean := false;
  v_apply_state boolean := false;
  v_failure_code text;
  v_failure_message text;
begin
  if p_provider is null or length(btrim(p_provider)) not between 1 and 80
     or p_provider_event_id is null or length(btrim(p_provider_event_id)) not between 1 and 255
     or p_provider_payment_id is null or length(btrim(p_provider_payment_id)) not between 1 and 255
     or p_provider_attempt_id is null or length(btrim(p_provider_attempt_id)) not between 1 and 255
     or p_event_type is null or length(btrim(p_event_type)) not between 1 and 120
     or p_resulting_attempt_status is null
     or p_resulting_attempt_status not in (
       'received','authentication_redirected','pending_authorization','authorized',
       'capture_requested','settled','paid','authentication_failed',
       'authorization_failed','capture_failed','failed_to_process',
       'risk_declined','cancelled','expired'
     )
     or p_amount is null or p_amount <= 0
     or p_currency is null or p_currency !~ '^[A-Z]{3}$'
     or p_payload_sha256 is null or p_payload_sha256 !~ '^[0-9a-f]{64}$'
     or p_provider_occurred_at is null
     or (p_failure_code is not null and p_failure_code !~ '^[a-z0-9_]{1,80}$') then
    raise exception 'INVALID_VERIFIED_PAYMENT_ATTEMPT_EVENT' using errcode = '22023';
  end if;

  -- Lock the parent PaymentIntent transaction first. This serializes attempt-number
  -- allocation and matches the lock order used by the PaymentIntent webhook RPC.
  select * into v_payment
  from public.payment_transactions
  where provider = btrim(p_provider)
    and provider_payment_id = btrim(p_provider_payment_id)
  for update;

  if not found then
    raise exception 'PAYMENT_TRANSACTION_NOT_FOUND' using errcode = 'P0002';
  end if;

  if v_payment.amount <> p_amount or v_payment.currency <> p_currency then
    raise exception 'PAYMENT_AMOUNT_OR_CURRENCY_MISMATCH' using errcode = '22023';
  end if;

  -- Event IDs are globally unique per provider across PaymentIntent and
  -- PaymentAttempt events, so the same webhook cannot be replayed across scopes.
  select * into v_existing
  from public.payment_provider_events
  where provider = btrim(p_provider)
    and provider_event_id = btrim(p_provider_event_id);

  if found then
    if v_existing.payload_sha256 <> p_payload_sha256
       or v_existing.payment_transaction_id <> v_payment.id
       or v_existing.resulting_attempt_status is null
       or v_existing.payment_attempt_id is null then
      raise exception 'PAYMENT_EVENT_IDEMPOTENCY_CONFLICT' using errcode = '23505';
    end if;

    select * into v_attempt
    from public.payment_attempts
    where id = v_existing.payment_attempt_id;

    return jsonb_build_object(
      'duplicate', true,
      'payment_transaction_id', v_payment.id,
      'payment_attempt_id', v_attempt.id,
      'attempt_number', v_attempt.attempt_number,
      'attempt_status', v_attempt.status,
      'payment_status', v_payment.payment_status
    );
  end if;

  select * into v_attempt
  from public.payment_attempts
  where provider = btrim(p_provider)
    and provider_attempt_id = btrim(p_provider_attempt_id)
  for update;

  if found then
    if v_attempt.payment_transaction_id <> v_payment.id then
      raise exception 'PAYMENT_ATTEMPT_IDENTITY_CONFLICT' using errcode = '23505';
    end if;
    v_attempt_id := v_attempt.id;
    v_attempt_number := v_attempt.attempt_number;
  else
    select coalesce(max(attempt_number), 0) + 1
      into v_attempt_number
    from public.payment_attempts
    where payment_transaction_id = v_payment.id;

    v_failure_code := case
      when p_resulting_attempt_status in (
        'authentication_failed','authorization_failed','capture_failed',
        'failed_to_process','risk_declined'
      ) then coalesce(p_failure_code, p_resulting_attempt_status)
      else null
    end;

    v_failure_message := case p_resulting_attempt_status
      when 'authentication_failed' then 'Authentication failed. Try another payment method.'
      when 'authorization_failed' then 'Payment was declined. Try another payment method.'
      when 'capture_failed' then 'Payment could not be completed. Try again.'
      when 'failed_to_process' then 'Payment could not be processed. Try again.'
      when 'risk_declined' then 'Payment could not be approved. Try another payment method.'
      else null
    end;

    insert into public.payment_attempts (
      payment_transaction_id, provider, provider_attempt_id, attempt_number,
      status, failure_code, failure_message, provider_created_at,
      last_provider_event_at, last_provider_event_id
    ) values (
      v_payment.id, btrim(p_provider), btrim(p_provider_attempt_id),
      v_attempt_number, p_resulting_attempt_status, v_failure_code,
      v_failure_message, p_provider_occurred_at, p_provider_occurred_at,
      btrim(p_provider_event_id)
    ) returning * into v_attempt;

    v_attempt_id := v_attempt.id;
    v_is_new := true;
    v_apply_state := true;
  end if;

  if not v_is_new then
    -- Keep the audit event even when it is stale. Provider timestamps plus a
    -- monotonic state rank prevent delayed deliveries from regressing an attempt.
    if p_provider_occurred_at > v_attempt.last_provider_event_at then
      v_apply_state := true;
    elsif p_provider_occurred_at = v_attempt.last_provider_event_at then
      v_apply_state := (
        case p_resulting_attempt_status
          when 'received' then 10
          when 'authentication_redirected' then 20
          when 'pending_authorization' then 30
          when 'authorized' then 40
          when 'capture_requested' then 50
          when 'settled' then 60
          when 'paid' then 70
          else 80
        end
        >
        case v_attempt.status
          when 'received' then 10
          when 'authentication_redirected' then 20
          when 'pending_authorization' then 30
          when 'authorized' then 40
          when 'capture_requested' then 50
          when 'settled' then 60
          when 'paid' then 70
          else 80
        end
      );
    end if;

    if v_apply_state then
      v_failure_code := case
        when p_resulting_attempt_status in (
          'authentication_failed','authorization_failed','capture_failed',
          'failed_to_process','risk_declined'
        ) then coalesce(p_failure_code, p_resulting_attempt_status)
        else null
      end;

      v_failure_message := case v_failure_code
        when 'authentication_failed' then 'Authentication failed. Try another payment method.'
        when 'authorization_failed' then 'Payment was declined. Try another payment method.'
        when 'capture_failed' then 'Payment could not be completed. Try again.'
        when 'failed_to_process' then 'Payment could not be processed. Try again.'
        when 'risk_declined' then 'Payment could not be approved. Try another payment method.'
        else null
      end;

      update public.payment_attempts
      set status = p_resulting_attempt_status,
          failure_code = v_failure_code,
          failure_message = v_failure_message,
          last_provider_event_at = p_provider_occurred_at,
          last_provider_event_id = btrim(p_provider_event_id),
          updated_at = now()
      where id = v_attempt.id
      returning * into v_attempt;
    end if;
  end if;

  insert into public.payment_provider_events (
    provider, provider_event_id, provider_payment_id,
    payment_transaction_id, payment_attempt_id, event_type,
    resulting_payment_status, resulting_attempt_status,
    amount, currency, payload_sha256, provider_occurred_at
  ) values (
    btrim(p_provider), btrim(p_provider_event_id), btrim(p_provider_payment_id),
    v_payment.id, v_attempt.id, btrim(p_event_type),
    null, p_resulting_attempt_status,
    p_amount, p_currency, p_payload_sha256, p_provider_occurred_at
  ) returning id into v_event_id;

  return jsonb_build_object(
    'duplicate', false,
    'applied', v_apply_state,
    'event_id', v_event_id,
    'payment_transaction_id', v_payment.id,
    'payment_attempt_id', v_attempt.id,
    'attempt_number', v_attempt.attempt_number,
    'attempt_status', v_attempt.status,
    'payment_status', v_payment.payment_status
  );
end;
$$;

revoke all on function public.apply_verified_payment_attempt_event(
  text,text,text,text,text,text,numeric,text,text,timestamptz,text
) from public, anon, authenticated;
grant execute on function public.apply_verified_payment_attempt_event(
  text,text,text,text,text,text,numeric,text,text,timestamptz,text
) to service_role;

comment on table public.payment_attempts is
  'Provider-specific individual payment attempts nested under one local PaymentIntent transaction. Raw provider failure details and payment instrument data are not stored.';
comment on function public.apply_verified_payment_attempt_event(
  text,text,text,text,text,text,numeric,text,text,timestamptz,text
) is
  'Service-only, idempotent PaymentAttempt event application. Logs stale events without allowing them to regress the current attempt or parent PaymentIntent transaction.';
