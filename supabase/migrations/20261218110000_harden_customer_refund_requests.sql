-- Forward-only hardening for customer refund request serialization and idempotency.
-- Provider execution remains server-only; this RPC only reserves a refund request.

create or replace function public.customer_request_refund(
  p_customer_id uuid,
  p_order_id uuid,
  p_payment_transaction_id uuid,
  p_amount numeric,
  p_reason_code text,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders%rowtype;
  v_payment public.payment_transactions%rowtype;
  v_refund public.refund_records%rowtype;
  v_reserved numeric;
  v_available numeric;
begin
  if p_customer_id is null or p_order_id is null or p_payment_transaction_id is null then
    raise exception 'REFUND_REQUEST_INVALID' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'REFUND_AMOUNT_INVALID' using errcode = '22023';
  end if;
  if p_reason_code is null or pg_catalog.length(pg_catalog.btrim(p_reason_code)) < 1
     or pg_catalog.length(pg_catalog.btrim(p_reason_code)) > 80 then
    raise exception 'REFUND_REASON_INVALID' using errcode = '22023';
  end if;
  if p_idempotency_key is null or pg_catalog.length(pg_catalog.btrim(p_idempotency_key)) < 8
     or pg_catalog.length(pg_catalog.btrim(p_idempotency_key)) > 120 then
    raise exception 'REFUND_IDEMPOTENCY_INVALID' using errcode = '22023';
  end if;

  -- Serialize a key globally, not per customer, so cross-customer key reuse
  -- deterministically returns a named idempotency conflict instead of a race.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('refund:' || pg_catalog.btrim(p_idempotency_key), 0)
  );

  select * into v_refund
  from public.refund_records
  where idempotency_key = pg_catalog.btrim(p_idempotency_key);
  if found then
    if v_refund.customer_id <> p_customer_id
       or v_refund.order_id <> p_order_id
       or v_refund.payment_transaction_id <> p_payment_transaction_id
       or v_refund.amount <> p_amount
       or v_refund.reason_code <> pg_catalog.btrim(p_reason_code) then
      raise exception 'REFUND_IDEMPOTENCY_CONFLICT' using errcode = '23505';
    end if;
    return pg_catalog.jsonb_build_object(
      'id', v_refund.id,
      'refund_status', v_refund.refund_status,
      'amount', v_refund.amount,
      'currency', v_refund.currency,
      'created_at', v_refund.created_at
    );
  end if;

  -- Match webhook lock ordering (payment first, then order) to avoid deadlocks.
  select * into v_payment
  from public.payment_transactions
  where id = p_payment_transaction_id
    and order_id = p_order_id
    and customer_id = p_customer_id
  for update;
  if not found then
    raise exception 'PAYMENT_NOT_FOUND' using errcode = 'P0002';
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id and customer_id = p_customer_id
  for update;
  if not found then
    raise exception 'ORDER_NOT_FOUND' using errcode = 'P0002';
  end if;
  if v_order.order_status not in ('paid', 'processing', 'shipped', 'delivered', 'partially_refunded') then
    raise exception 'ORDER_NOT_REFUNDABLE' using errcode = 'P0001';
  end if;
  if v_payment.payment_status not in ('succeeded', 'partially_refunded')
     or v_payment.verified_at is null then
    raise exception 'PAYMENT_NOT_VERIFIED' using errcode = 'P0001';
  end if;
  if v_payment.currency <> v_order.currency then
    raise exception 'PAYMENT_CURRENCY_MISMATCH' using errcode = 'P0001';
  end if;

  select pg_catalog.coalesce(pg_catalog.sum(amount), 0) into v_reserved
  from public.refund_records
  where payment_transaction_id = p_payment_transaction_id
    and refund_status in ('requested', 'approved', 'processing', 'succeeded');

  v_available := v_payment.amount - v_reserved;
  if p_amount > v_available then
    raise exception 'REFUND_AMOUNT_EXCEEDS_REMAINING' using errcode = '22023';
  end if;

  insert into public.refund_records (
    order_id, payment_transaction_id, customer_id, amount,
    currency, reason_code, refund_status, idempotency_key
  ) values (
    p_order_id, p_payment_transaction_id, p_customer_id, p_amount,
    v_payment.currency, pg_catalog.btrim(p_reason_code), 'requested',
    pg_catalog.btrim(p_idempotency_key)
  )
  returning * into v_refund;

  return pg_catalog.jsonb_build_object(
    'id', v_refund.id,
    'refund_status', v_refund.refund_status,
    'amount', v_refund.amount,
    'currency', v_refund.currency,
    'created_at', v_refund.created_at
  );
end;
$$;

revoke all on function public.customer_request_refund(uuid, uuid, uuid, numeric, text, text)
  from public, anon, authenticated;
grant execute on function public.customer_request_refund(uuid, uuid, uuid, numeric, text, text)
  to service_role;

revoke insert, update, delete on public.refund_records from anon, authenticated;
grant select on public.refund_records to authenticated;
grant select, insert, update on public.refund_records to service_role;

comment on function public.customer_request_refund(uuid, uuid, uuid, numeric, text, text)
  is 'Creates an idempotent refund request against a verified captured payment. Uses payment-then-order locking and does not issue a provider refund.';
