-- Apply a previously verified Airwallex PaymentIntent snapshot under ledger locks.
-- The Edge Function retrieves and validates the provider snapshot. This RPC
-- rechecks local linkage, freshness and state transitions before any mutation.

create table if not exists public.payment_reconciliation_audits (
  id uuid primary key default gen_random_uuid(),
  provider text not null check (length(btrim(provider)) between 1 and 80),
  payment_transaction_id uuid not null references public.payment_transactions(id) on delete restrict,
  payment_intent_id uuid not null references public.payment_intents(id) on delete restrict,
  provider_payment_id text not null check (length(btrim(provider_payment_id)) between 1 and 255),
  snapshot_fingerprint text not null check (snapshot_fingerprint ~ '^[0-9a-f]{64}$'),
  provider_status text not null check (length(btrim(provider_status)) between 1 and 80),
  provider_updated_at timestamptz not null,
  local_status_before text not null,
  local_status_after text not null,
  decision text not null check (decision in ('applied','noop','review')),
  reason_code text not null check (reason_code ~ '^[A-Z0-9_]{1,100}$'),
  order_status_after text not null,
  created_at timestamptz not null default now(),
  unique (provider, payment_transaction_id, snapshot_fingerprint)
);

create index if not exists payment_reconciliation_audits_transaction_idx
  on public.payment_reconciliation_audits(payment_transaction_id, created_at desc);

alter table public.payment_reconciliation_audits enable row level security;
revoke all on public.payment_reconciliation_audits from public, anon, authenticated;
grant select, insert on public.payment_reconciliation_audits to service_role;

create or replace function public.apply_airwallex_payment_reconciliation(
  p_payment_transaction_id uuid,
  p_provider_payment_id text,
  p_expected_local_status text,
  p_provider_status text,
  p_provider_amount numeric,
  p_provider_currency text,
  p_provider_updated_at timestamptz,
  p_snapshot_fingerprint text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payment public.payment_transactions%rowtype;
  v_order public.orders%rowtype;
  v_intent public.payment_intents%rowtype;
  v_existing public.payment_reconciliation_audits%rowtype;
  v_latest_event public.payment_provider_events%rowtype;
  v_target_status text;
  v_decision text := 'noop';
  v_reason text := 'UNKNOWN_OR_UNSUPPORTED_PROVIDER_STATUS';
  v_order_status text;
  v_now timestamptz := now();
begin
  if p_payment_transaction_id is null
     or p_provider_payment_id is null
     or length(btrim(p_provider_payment_id)) not between 1 and 255
     or p_expected_local_status is null
     or p_expected_local_status not in (
       'created','requires_action','processing','succeeded','failed',
       'cancelled','partially_refunded','refunded'
     )
     or p_provider_status is null
     or length(btrim(p_provider_status)) not between 1 and 80
     or p_provider_amount is null or p_provider_amount <= 0
     or p_provider_currency is null
     or upper(btrim(p_provider_currency)) !~ '^[A-Z]{3}$'
     or p_provider_updated_at is null
     or p_snapshot_fingerprint is null
     or p_snapshot_fingerprint !~ '^[0-9a-f]{64}$' then
    raise exception 'INVALID_PAYMENT_RECONCILIATION_REQUEST' using errcode = '22023';
  end if;

  -- Canonical lock order: payment transaction -> order -> payment intent.
  select * into v_payment
  from public.payment_transactions
  where id = p_payment_transaction_id
  for update;
  if not found then
    raise exception 'PAYMENT_TRANSACTION_NOT_FOUND' using errcode = 'P0002';
  end if;

  select * into v_order
  from public.orders
  where id = v_payment.order_id
  for update;
  if not found then
    raise exception 'ORDER_NOT_FOUND' using errcode = 'P0002';
  end if;

  select * into v_intent
  from public.payment_intents
  where payment_transaction_id = v_payment.id
  for update;
  if not found then
    raise exception 'PAYMENT_INTENT_NOT_FOUND' using errcode = 'P0002';
  end if;

  if v_payment.provider is distinct from 'airwallex'
     or v_intent.provider is distinct from 'airwallex'
     or v_intent.provider_intent_id is distinct from btrim(p_provider_payment_id)
     or v_payment.provider_payment_id is distinct from btrim(p_provider_payment_id)
     or v_intent.order_id <> v_payment.order_id
     or v_intent.customer_id <> v_payment.customer_id
     or v_order.customer_id <> v_payment.customer_id
     or v_intent.amount <> v_payment.amount
     or v_intent.currency <> upper(btrim(v_payment.currency::text)) then
    raise exception 'PAYMENT_RECONCILIATION_LINK_MISMATCH' using errcode = '22023';
  end if;

  select * into v_existing
  from public.payment_reconciliation_audits
  where provider = 'airwallex'
    and payment_transaction_id = v_payment.id
    and snapshot_fingerprint = p_snapshot_fingerprint;
  if found then
    return jsonb_build_object(
      'duplicate', true,
      'applied', v_existing.decision = 'applied',
      'decision', v_existing.decision,
      'reason', v_existing.reason_code,
      'payment_status', v_existing.local_status_after,
      'order_status', v_existing.order_status_after,
      'audit_id', v_existing.id
    );
  end if;

  if v_payment.payment_status <> p_expected_local_status then
    raise exception 'PAYMENT_RECONCILIATION_LOCAL_STATE_CHANGED' using errcode = '40001';
  end if;

  v_order_status := v_order.order_status;

  if p_provider_amount <> v_payment.amount
     or upper(btrim(p_provider_currency)) <> upper(btrim(v_payment.currency::text)) then
    v_decision := 'review';
    v_reason := 'AMOUNT_OR_CURRENCY_MISMATCH';
  elsif p_provider_updated_at > v_now + interval '60 seconds' then
    v_decision := 'noop';
    v_reason := 'PROVIDER_SNAPSHOT_FROM_FUTURE';
  else
    select * into v_latest_event
    from public.payment_provider_events
    where provider = 'airwallex'
      and payment_transaction_id = v_payment.id
    order by received_at desc
    limit 1;

    if found and (
      v_latest_event.provider_occurred_at is null
      or p_provider_updated_at < v_latest_event.provider_occurred_at
    ) then
      v_decision := 'noop';
      v_reason := 'STALE_PROVIDER_SNAPSHOT';
    elsif v_payment.payment_status in ('succeeded','partially_refunded','refunded') then
      if p_provider_status = 'SUCCEEDED' then
        v_decision := 'noop';
        v_reason := 'ALREADY_CAPTURED';
      else
        v_decision := 'review';
        v_reason := 'PROVIDER_SNAPSHOT_CONFLICTS_WITH_CAPTURE';
      end if;
    elsif v_payment.payment_status in ('failed','cancelled') then
      v_decision := 'review';
      v_reason := 'LOCAL_TERMINAL_STATE_REQUIRES_MANUAL_REVIEW';
    else
      v_target_status := case p_provider_status
        when 'REQUIRES_PAYMENT_METHOD' then 'requires_action'
        when 'REQUIRES_CUSTOMER_ACTION' then 'requires_action'
        when 'PENDING' then 'processing'
        when 'SUCCEEDED' then 'succeeded'
        when 'CANCELLED' then 'cancelled'
        else null
      end;

      if v_target_status is null then
        v_decision := 'noop';
        v_reason := 'UNKNOWN_OR_UNSUPPORTED_PROVIDER_STATUS';
      elsif v_payment.payment_status = 'processing'
            and v_target_status = 'requires_action' then
        v_decision := 'noop';
        v_reason := 'WOULD_REGRESS_LOCAL_STATE';
      else
        v_decision := 'applied';
        v_reason := 'PROVIDER_STATE_RECONCILED';
      end if;
    end if;
  end if;

  if v_decision = 'applied' then
    if v_target_status = 'succeeded' then
      update public.payment_transactions
      set payment_status = 'succeeded',
          verified_at = coalesce(verified_at, v_now),
          updated_at = v_now
      where id = v_payment.id;

      if v_order.order_status = 'pending_payment'
         and v_order.pricing_status = 'finalized'
         and v_order.reservation_released_at is null
         and v_order.reservation_expires_at > v_now
         and upper(btrim(v_order.currency::text)) = upper(btrim(p_provider_currency))
         and v_order.grand_total = v_payment.amount then
        update public.orders
        set order_status = 'paid',
            reservation_expires_at = null,
            updated_at = v_now
        where id = v_order.id;
        v_order_status := 'paid';
      elsif v_order.order_status in ('paid','processing','shipped','delivered','partially_refunded') then
        v_order_status := v_order.order_status;
      else
        update public.orders
        set order_status = 'disputed', updated_at = v_now
        where id = v_order.id;
        v_order_status := 'disputed';
      end if;
    else
      update public.payment_transactions
      set payment_status = v_target_status, updated_at = v_now
      where id = v_payment.id;
    end if;

    -- Keep the intent synchronized even in isolated deployments where the
    -- transaction synchronization trigger has not yet been installed.
    update public.payment_intents
    set status = v_target_status, updated_at = v_now
    where id = v_intent.id;
  end if;

  select * into v_payment from public.payment_transactions where id = v_payment.id;
  insert into public.payment_reconciliation_audits (
    provider, payment_transaction_id, payment_intent_id, provider_payment_id,
    snapshot_fingerprint, provider_status, provider_updated_at,
    local_status_before, local_status_after, decision, reason_code, order_status_after
  ) values (
    'airwallex', v_payment.id, v_intent.id, btrim(p_provider_payment_id),
    p_snapshot_fingerprint, p_provider_status, p_provider_updated_at,
    p_expected_local_status, v_payment.payment_status, v_decision, v_reason, v_order_status
  ) returning * into v_existing;

  return jsonb_build_object(
    'duplicate', false,
    'applied', v_decision = 'applied',
    'decision', v_decision,
    'reason', v_reason,
    'payment_status', v_payment.payment_status,
    'order_status', v_order_status,
    'audit_id', v_existing.id
  );
end;
$$;

revoke all on function public.apply_airwallex_payment_reconciliation(
  uuid,text,text,text,numeric,text,timestamptz,text
) from public, anon, authenticated;
grant execute on function public.apply_airwallex_payment_reconciliation(
  uuid,text,text,text,numeric,text,timestamptz,text
) to service_role;

comment on table public.payment_reconciliation_audits is
  'Sanitized, idempotent audit ledger for provider PaymentIntent reconciliation. Stores snapshot fingerprints and state decisions, never raw provider payloads or payment instrument data.';
comment on function public.apply_airwallex_payment_reconciliation(
  uuid,text,text,text,numeric,text,timestamptz,text
) is
  'Service-only, row-locked reconciliation apply operation. Rechecks local linkage and webhook freshness, records every decision, and applies only forward-safe PaymentIntent states.';
