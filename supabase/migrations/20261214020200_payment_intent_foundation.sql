-- Provider-neutral payment intent foundation.
-- This records an authenticated buyer's intent to pay a finalized order.
-- It does not contact a payment provider, create a charge, or mark an order paid.

create table if not exists public.payment_intents (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  customer_id uuid not null references auth.users(id) on delete restrict,
  amount numeric not null check (amount > 0),
  currency character(3) not null check (currency ~ '^[A-Z]{3}$'),
  provider text,
  provider_intent_id text,
  status text not null default 'created'
    check (status in ('created','requires_action','processing','succeeded','failed','cancelled','expired')),
  idempotency_key text not null check (length(btrim(idempotency_key)) between 8 and 120),
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (customer_id, idempotency_key)
);

create unique index if not exists payment_intents_provider_reference_uidx
  on public.payment_intents(provider, provider_intent_id)
  where provider is not null and provider_intent_id is not null;

create index if not exists payment_intents_order_created_idx
  on public.payment_intents(order_id, created_at desc);

create index if not exists payment_intents_customer_created_idx
  on public.payment_intents(customer_id, created_at desc);

create unique index if not exists payment_intents_one_active_per_order_uidx
  on public.payment_intents(order_id)
  where status in ('created','requires_action','processing');

alter table public.payment_intents enable row level security;
revoke all on public.payment_intents from public, anon, authenticated;
grant select, insert, update on public.payment_intents to service_role;

create or replace function public.create_payment_intent(
  p_customer_id uuid,
  p_order_id uuid,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders%rowtype;
  v_intent public.payment_intents%rowtype;
begin
  if p_customer_id is null or p_order_id is null
     or p_idempotency_key is null
     or length(btrim(p_idempotency_key)) not between 8 and 120 then
    raise exception 'INVALID_PAYMENT_INTENT_REQUEST' using errcode = '22023';
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id and customer_id = p_customer_id
  for update;

  if not found then
    raise exception 'ORDER_NOT_FOUND' using errcode = 'P0002';
  end if;

  select * into v_intent
  from public.payment_intents
  where customer_id = p_customer_id
    and idempotency_key = btrim(p_idempotency_key);

  if found then
    if v_intent.order_id <> p_order_id then
      raise exception 'PAYMENT_IDEMPOTENCY_CONFLICT' using errcode = '23505';
    end if;
    return jsonb_build_object(
      'payment_intent_id', v_intent.id,
      'order_id', v_intent.order_id,
      'amount', v_intent.amount,
      'currency', v_intent.currency,
      'status', v_intent.status,
      'reused', true
    );
  end if;

  if v_order.order_status <> 'pending_payment' then
    raise exception 'ORDER_NOT_PAYABLE' using errcode = '22023';
  end if;
  if v_order.pricing_status <> 'finalized' then
    raise exception 'ORDER_PRICING_NOT_FINALIZED' using errcode = '22023';
  end if;
  if v_order.reservation_released_at is not null
     or v_order.reservation_expires_at is null
     or v_order.reservation_expires_at <= now() then
    raise exception 'ORDER_RESERVATION_EXPIRED' using errcode = '22023';
  end if;
  if v_order.grand_total is null or v_order.grand_total <= 0
     or btrim(v_order.currency::text) !~ '^[A-Z]{3}
    raise exception 'INVALID_ORDER_TOTAL' using errcode = '22023';
  end if;

  select * into v_intent
  from public.payment_intents
  where order_id = p_order_id
    and status in ('created','requires_action','processing')
  order by created_at desc
  limit 1
  for update;

  if found then
    return jsonb_build_object(
      'payment_intent_id', v_intent.id,
      'order_id', v_intent.order_id,
      'amount', v_intent.amount,
      'currency', v_intent.currency,
      'status', v_intent.status,
      'reused', true
    );
  end if;

  insert into public.payment_intents (
    order_id, customer_id, amount, currency, status, idempotency_key,
    expires_at
  ) values (
    v_order.id, p_customer_id, v_order.grand_total, v_order.currency,
    'created', btrim(p_idempotency_key), v_order.reservation_expires_at
  )
  returning * into v_intent;

  return jsonb_build_object(
    'payment_intent_id', v_intent.id,
    'order_id', v_intent.order_id,
    'amount', v_intent.amount,
    'currency', v_intent.currency,
    'status', v_intent.status,
    'reused', false
  );
exception when unique_violation then
  raise exception 'PAYMENT_INTENT_ALREADY_EXISTS' using errcode = '23505';
end;
$$;

revoke all on function public.create_payment_intent(uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function public.create_payment_intent(uuid, uuid, text)
  to service_role;

comment on table public.payment_intents is
  'Server-managed payment attempts. A created intent is not a charge and does not mean an order is paid.';
comment on function public.create_payment_intent(uuid, uuid, text) is
  'Creates or reuses one active payment intent for a buyer-owned, finalized order with a live inventory reservation.';
 then
    raise exception 'INVALID_ORDER_TOTAL' using errcode = '22023';
  end if;

  select * into v_intent
  from public.payment_intents
  where order_id = p_order_id
    and status in ('created','requires_action','processing')
  order by created_at desc
  limit 1
  for update;

  if found then
    return jsonb_build_object(
      'payment_intent_id', v_intent.id,
      'order_id', v_intent.order_id,
      'amount', v_intent.amount,
      'currency', v_intent.currency,
      'status', v_intent.status,
      'reused', true
    );
  end if;

  insert into public.payment_intents (
    order_id, customer_id, amount, currency, status, idempotency_key,
    expires_at
  ) values (
    v_order.id, p_customer_id, v_order.grand_total, v_order.currency,
    'created', btrim(p_idempotency_key), v_order.reservation_expires_at
  )
  returning * into v_intent;

  return jsonb_build_object(
    'payment_intent_id', v_intent.id,
    'order_id', v_intent.order_id,
    'amount', v_intent.amount,
    'currency', v_intent.currency,
    'status', v_intent.status,
    'reused', false
  );
exception when unique_violation then
  raise exception 'PAYMENT_INTENT_ALREADY_EXISTS' using errcode = '23505';
end;
$$;

revoke all on function public.create_payment_intent(uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function public.create_payment_intent(uuid, uuid, text)
  to service_role;

comment on table public.payment_intents is
  'Server-managed payment attempts. A created intent is not a charge and does not mean an order is paid.';
comment on function public.create_payment_intent(uuid, uuid, text) is
  'Creates or reuses one active payment intent for a buyer-owned, finalized order with a live inventory reservation.';
