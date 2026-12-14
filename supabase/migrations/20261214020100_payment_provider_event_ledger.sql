-- Provider-neutral payment webhook event ledger.
-- Provider-specific Edge Functions must verify signatures before calling the RPC.
-- No client role may create payment rows or mark an order as paid.

create table if not exists public.payment_provider_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null check (length(btrim(provider)) between 1 and 80),
  provider_event_id text not null check (length(btrim(provider_event_id)) between 1 and 255),
  provider_payment_id text not null check (length(btrim(provider_payment_id)) between 1 and 255),
  payment_transaction_id uuid not null references public.payment_transactions(id) on delete restrict,
  event_type text not null check (length(btrim(event_type)) between 1 and 120),
  resulting_payment_status text not null check (
    resulting_payment_status in ('requires_action','processing','succeeded','failed','cancelled')
  ),
  amount numeric not null check (amount > 0),
  currency character(3) not null check (currency ~ '^[A-Z]{3}$'),
  payload_sha256 text not null check (payload_sha256 ~ '^[0-9a-f]{64}$'),
  provider_occurred_at timestamptz,
  received_at timestamptz not null default now(),
  processed_at timestamptz not null default now(),
  unique (provider, provider_event_id)
);

create index if not exists payment_provider_events_transaction_idx
  on public.payment_provider_events(payment_transaction_id, received_at desc);

create unique index if not exists payment_transactions_provider_payment_uidx
  on public.payment_transactions(provider, provider_payment_id)
  where provider_payment_id is not null;

alter table public.payment_provider_events enable row level security;
revoke all on public.payment_provider_events from public, anon, authenticated;
grant select, insert, update on public.payment_provider_events to service_role;

-- Payment rows are server-managed. Client roles remain read-only under RLS.
grant select, insert, update on public.payment_transactions to service_role;

-- The only supported entry point for a provider adapter after cryptographic
-- signature verification. It is intentionally inaccessible to client roles.
create or replace function public.apply_verified_payment_provider_event(
  p_provider text,
  p_provider_event_id text,
  p_provider_payment_id text,
  p_event_type text,
  p_resulting_payment_status text,
  p_amount numeric,
  p_currency text,
  p_payload_sha256 text,
  p_provider_occurred_at timestamptz default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payment public.payment_transactions%rowtype;
  v_order public.orders%rowtype;
  v_event_id uuid;
  v_existing public.payment_provider_events%rowtype;
  v_order_status text;
  v_duplicate boolean := false;
begin
  if p_provider is null or length(btrim(p_provider)) not between 1 and 80
     or p_provider_event_id is null or length(btrim(p_provider_event_id)) not between 1 and 255
     or p_provider_payment_id is null or length(btrim(p_provider_payment_id)) not between 1 and 255
     or p_event_type is null or length(btrim(p_event_type)) not between 1 and 120
     or p_resulting_payment_status is null
     or p_resulting_payment_status not in ('requires_action','processing','succeeded','failed','cancelled')
     or p_amount is null or p_amount <= 0
     or p_currency is null or p_currency !~ '^[A-Z]{3}$'
     or p_payload_sha256 is null or p_payload_sha256 !~ '^[0-9a-f]{64}$' then
    raise exception 'INVALID_VERIFIED_PAYMENT_EVENT' using errcode = '22023';
  end if;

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

  select * into v_existing
  from public.payment_provider_events
  where provider = btrim(p_provider)
    and provider_event_id = btrim(p_provider_event_id);

  if found then
    if v_existing.payload_sha256 <> p_payload_sha256
       or v_existing.payment_transaction_id <> v_payment.id then
      raise exception 'PAYMENT_EVENT_IDEMPOTENCY_CONFLICT' using errcode = '23505';
    end if;
    v_duplicate := true;
    return jsonb_build_object(
      'duplicate', true,
      'payment_transaction_id', v_payment.id,
      'payment_status', v_payment.payment_status
    );
  end if;

  insert into public.payment_provider_events (
    provider, provider_event_id, provider_payment_id,
    payment_transaction_id, event_type, resulting_payment_status,
    amount, currency, payload_sha256, provider_occurred_at
  ) values (
    btrim(p_provider), btrim(p_provider_event_id), btrim(p_provider_payment_id),
    v_payment.id, btrim(p_event_type), p_resulting_payment_status,
    p_amount, p_currency, p_payload_sha256, p_provider_occurred_at
  ) returning id into v_event_id;

  select * into v_order
  from public.orders
  where id = v_payment.order_id
  for update;

  if p_resulting_payment_status = 'succeeded' then
    -- Never let a late or incorrectly priced capture silently become a paid order.
    -- The capture is recorded as verified, while the order is flagged for reconciliation.
    update public.payment_transactions
    set payment_status = 'succeeded',
        verified_at = coalesce(verified_at, now()),
        updated_at = now()
    where id = v_payment.id;

    if v_order.order_status = 'pending_payment'
       and v_order.pricing_status = 'finalized'
       and v_order.reservation_released_at is null
       and v_order.reservation_expires_at > now()
       and v_order.currency = p_currency
       and v_order.grand_total = p_amount then
      update public.orders
      set order_status = 'paid',
          reservation_expires_at = null,
          updated_at = now()
      where id = v_order.id;
      v_order_status := 'paid';
    elsif v_order.order_status in ('paid','processing','shipped','delivered','partially_refunded') then
      v_order_status := v_order.order_status;
    else
      update public.orders
      set order_status = 'disputed',
          updated_at = now()
      where id = v_order.id;
      v_order_status := 'disputed';
    end if;
  else
    -- Out-of-order failure/cancel events must never downgrade a captured payment.
    if v_payment.payment_status not in ('succeeded','partially_refunded','refunded') then
      update public.payment_transactions
      set payment_status = p_resulting_payment_status,
          updated_at = now()
      where id = v_payment.id;
    end if;
    v_order_status := v_order.order_status;
  end if;

  return jsonb_build_object(
    'duplicate', false,
    'event_id', v_event_id,
    'payment_transaction_id', v_payment.id,
    'payment_status', case
      when p_resulting_payment_status = 'succeeded' then 'succeeded'
      when v_payment.payment_status in ('succeeded','partially_refunded','refunded') then v_payment.payment_status
      else p_resulting_payment_status
    end,
    'order_status', v_order_status
  );
end;
$$;

revoke all on function public.apply_verified_payment_provider_event(
  text,text,text,text,text,numeric,text,text,timestamptz
) from public, anon, authenticated;
grant execute on function public.apply_verified_payment_provider_event(
  text,text,text,text,text,numeric,text,text,timestamptz
) to service_role;

comment on table public.payment_provider_events is
  'Minimal provider webhook event ledger. Stores event identifiers and payload hashes, never raw webhook payloads or card data.';
comment on function public.apply_verified_payment_provider_event(
  text,text,text,text,text,numeric,text,text,timestamptz
) is
  'Applies a provider event only after a trusted Edge Function has verified its signature. Idempotent by provider/event ID.';
