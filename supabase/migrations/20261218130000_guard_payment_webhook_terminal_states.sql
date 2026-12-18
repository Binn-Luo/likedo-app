-- Prevent delayed non-terminal provider events from regressing terminal payment states.
-- This is a forward-only replacement; provider event audit rows are still retained.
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
  v_effective_status text;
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

  select * into v_order from public.orders where id = v_payment.order_id for update;

  if p_resulting_payment_status = 'succeeded' then
    update public.payment_transactions
    set payment_status = 'succeeded',
        verified_at = coalesce(verified_at, now()),
        updated_at = now()
    where id = v_payment.id;
    v_effective_status := 'succeeded';

    if v_order.order_status = 'pending_payment'
       and v_order.pricing_status = 'finalized'
       and v_order.reservation_released_at is null
       and v_order.reservation_expires_at > now()
       and v_order.currency = p_currency
       and v_order.grand_total = p_amount then
      update public.orders set order_status = 'paid',
        reservation_expires_at = null, updated_at = now()
      where id = v_order.id;
      v_order_status := 'paid';
    elsif v_order.order_status in ('paid','processing','shipped','delivered','partially_refunded') then
      v_order_status := v_order.order_status;
    else
      update public.orders set order_status = 'disputed', updated_at = now()
      where id = v_order.id;
      v_order_status := 'disputed';
    end if;
  else
    -- Terminal outcomes are immutable: delayed processing/requires_action cannot
    -- reopen failed/cancelled payments, and no non-success event can downgrade a capture.
    if v_payment.payment_status not in
      ('succeeded','partially_refunded','refunded','failed','cancelled') then
      -- Processing is forward of requires_action; never move backwards.
      if not (v_payment.payment_status = 'processing'
              and p_resulting_payment_status = 'requires_action') then
        update public.payment_transactions
        set payment_status = p_resulting_payment_status, updated_at = now()
        where id = v_payment.id;
        v_effective_status := p_resulting_payment_status;
      else
        v_effective_status := v_payment.payment_status;
      end if;
    else
      v_effective_status := v_payment.payment_status;
    end if;
    v_order_status := v_order.order_status;
  end if;

  return jsonb_build_object(
    'duplicate', false,
    'event_id', v_event_id,
    'payment_transaction_id', v_payment.id,
    'payment_status', coalesce(v_effective_status, v_payment.payment_status),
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
