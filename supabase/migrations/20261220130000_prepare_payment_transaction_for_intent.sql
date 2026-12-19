-- Prepare the authoritative local payment transaction before any provider API call.
-- This creates no external charge and never marks an order as paid.
-- Lock order matches the webhook path: transaction -> order -> payment intent.

create or replace function public.prepare_payment_transaction_for_intent(
  p_payment_intent_id uuid,
  p_provider text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_intent_snapshot public.payment_intents%rowtype;
  v_intent public.payment_intents%rowtype;
  v_order public.orders%rowtype;
  v_payment public.payment_transactions%rowtype;
  v_idempotency_key text;
  v_created boolean := false;
begin
  if p_payment_intent_id is null
     or p_provider is null
     or length(btrim(p_provider)) not between 2 and 80
     or btrim(p_provider) !~ '^[a-z][a-z0-9_]*$' then
    raise exception 'PAYMENT_TRANSACTION_PREPARATION_INVALID'
      using errcode = '22023';
  end if;

  -- Read only to derive the deterministic transaction key. All mutable
  -- invariants are rechecked after acquiring locks in the canonical order.
  select * into v_intent_snapshot
  from public.payment_intents
  where id = p_payment_intent_id;
  if not found then
    raise exception 'PAYMENT_INTENT_NOT_FOUND' using errcode = 'P0002';
  end if;

  v_idempotency_key := 'likedo-payment-intent:' || v_intent_snapshot.id::text;

  insert into public.payment_transactions (
    order_id, customer_id, provider, provider_payment_id,
    amount, currency, payment_status, idempotency_key
  ) values (
    v_intent_snapshot.order_id, v_intent_snapshot.customer_id,
    btrim(p_provider), null, v_intent_snapshot.amount,
    upper(btrim(v_intent_snapshot.currency)), 'created', v_idempotency_key
  )
  on conflict (idempotency_key) do nothing
  returning * into v_payment;

  if found then
    v_created := true;
  else
    select * into v_payment
    from public.payment_transactions
    where idempotency_key = v_idempotency_key
    for update;
    if not found then
      raise exception 'PAYMENT_TRANSACTION_PREPARATION_RETRY'
        using errcode = '40001';
    end if;
  end if;

  -- Match apply_verified_payment_provider_event() lock order.
  select * into v_order
  from public.orders
  where id = v_payment.order_id
  for update;
  if not found then
    raise exception 'ORDER_NOT_FOUND' using errcode = 'P0002';
  end if;

  select * into v_intent
  from public.payment_intents
  where id = p_payment_intent_id
  for update;
  if not found then
    raise exception 'PAYMENT_INTENT_NOT_FOUND' using errcode = 'P0002';
  end if;

  if v_payment.order_id <> v_intent.order_id
     or v_payment.customer_id <> v_intent.customer_id
     or v_payment.amount <> v_intent.amount
     or v_payment.currency <> upper(btrim(v_intent.currency))
     or v_payment.provider <> btrim(p_provider) then
    raise exception 'PAYMENT_TRANSACTION_IDEMPOTENCY_CONFLICT'
      using errcode = '23505';
  end if;

  if v_intent.payment_transaction_id is not null
     and v_intent.payment_transaction_id <> v_payment.id then
    raise exception 'PAYMENT_INTENT_ALREADY_LINKED'
      using errcode = '23505';
  end if;

  if v_intent.provider is not null and v_intent.provider <> btrim(p_provider) then
    raise exception 'PAYMENT_PROVIDER_MISMATCH' using errcode = '22023';
  end if;

  if v_intent.status not in ('created','requires_action','processing')
     or v_intent.expires_at is null
     or v_intent.expires_at <= now() then
    raise exception 'PAYMENT_INTENT_NOT_ACTIVE' using errcode = '22023';
  end if;

  if v_order.customer_id <> v_intent.customer_id
     or v_order.order_status <> 'pending_payment'
     or v_order.pricing_status <> 'finalized'
     or v_order.reservation_released_at is not null
     or v_order.reservation_expires_at is null
     or v_order.reservation_expires_at <= now()
     or v_order.grand_total <> v_intent.amount
     or upper(btrim(v_order.currency::text)) <> upper(btrim(v_intent.currency)) then
    raise exception 'ORDER_NOT_PAYABLE_FOR_PAYMENT'
      using errcode = '22023';
  end if;

  if v_payment.payment_status not in ('created','requires_action','processing') then
    raise exception 'PAYMENT_TRANSACTION_NOT_ACTIVE'
      using errcode = '22023';
  end if;

  update public.payment_intents
  set payment_transaction_id = v_payment.id,
      provider = coalesce(provider, btrim(p_provider)),
      updated_at = now()
  where id = v_intent.id;

  return jsonb_build_object(
    'payment_intent_id', v_intent.id,
    'payment_transaction_id', v_payment.id,
    'provider', v_payment.provider,
    'provider_payment_id', v_payment.provider_payment_id,
    'payment_status', v_payment.payment_status,
    'linked', true,
    'reused', not v_created
  );
end;
$$;

revoke all on function public.prepare_payment_transaction_for_intent(uuid, text)
  from public, anon, authenticated;
grant execute on function public.prepare_payment_transaction_for_intent(uuid, text)
  to service_role;

comment on function public.prepare_payment_transaction_for_intent(uuid, text) is
  'Creates or reuses the local provider transaction and links it to a finalized, live payment intent. Does not call a provider or charge a customer.';
