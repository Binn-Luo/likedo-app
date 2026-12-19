-- Verify refund request security, idempotency, amount reservations and state gates.
do $$
declare
  v_fn oid := 'public.customer_request_refund(uuid,uuid,uuid,numeric,text,text)'::regprocedure;
  v_def text;
  v_first jsonb;
  v_retry jsonb;
begin
  if not (select prosecdef from pg_proc where oid = v_fn) then
    raise exception 'REFUND_RPC_NOT_SECURITY_DEFINER';
  end if;
  if not (select proconfig @> array['search_path=""'] from pg_proc where oid = v_fn) then
    raise exception 'REFUND_RPC_SEARCH_PATH_NOT_EMPTY';
  end if;
  if has_function_privilege('anon', v_fn, 'EXECUTE')
     or has_function_privilege('authenticated', v_fn, 'EXECUTE')
     or not has_function_privilege('service_role', v_fn, 'EXECUTE') then
    raise exception 'REFUND_RPC_ACL_INVALID';
  end if;

  v_def := pg_get_functiondef(v_fn);
  if strpos(v_def, 'from public.payment_transactions') = 0
     or strpos(v_def, 'from public.orders') = 0
     or strpos(v_def, 'from public.payment_transactions') > strpos(v_def, 'from public.orders') then
    raise exception 'REFUND_LOCK_ORDER_MUST_BE_PAYMENT_THEN_ORDER';
  end if;

  v_first := public.customer_request_refund(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    30.00, 'damaged_item', 'refund-key-0001'
  );
  v_retry := public.customer_request_refund(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    30.00, 'damaged_item', 'refund-key-0001'
  );
  if v_first->>'id' <> v_retry->>'id' then
    raise exception 'REFUND_IDEMPOTENT_RETRY_CREATED_DUPLICATE';
  end if;
end $$;

create or replace function pg_temp.expect_refund_error(p_sql text, p_expected text)
returns void language plpgsql as $$
begin
  execute p_sql;
  raise exception 'EXPECTED_ERROR_NOT_RAISED';
exception when others then
  if sqlerrm = 'EXPECTED_ERROR_NOT_RAISED' then raise; end if;
  if position(p_expected in sqlerrm) = 0 then
    raise exception 'EXPECTED_%_GOT_%', p_expected, sqlerrm;
  end if;
end $$;

select pg_temp.expect_refund_error(
  $$select public.customer_request_refund(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    31.00, 'damaged_item', 'refund-key-0001')$$,
  'REFUND_IDEMPOTENCY_CONFLICT'
);

select pg_temp.expect_refund_error(
  $$select public.customer_request_refund(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    30.00, 'different_reason', 'refund-key-0001')$$,
  'REFUND_IDEMPOTENCY_CONFLICT'
);

select pg_temp.expect_refund_error(
  $$select public.customer_request_refund(
    '10000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000004',
    '30000000-0000-0000-0000-000000000005',
    30.00, 'damaged_item', 'refund-key-0001')$$,
  'REFUND_IDEMPOTENCY_CONFLICT'
);

select public.customer_request_refund(
  '10000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000001',
  70.00, 'missing_parts', 'refund-key-0002'
);

select pg_temp.expect_refund_error(
  $$select public.customer_request_refund(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    0.01, 'extra_refund', 'refund-key-0003')$$,
  'REFUND_AMOUNT_EXCEEDS_REMAINING'
);

select pg_temp.expect_refund_error(
  $$select public.customer_request_refund(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '30000000-0000-0000-0000-000000000002',
    10.00, 'not_paid', 'refund-key-0004')$$,
  'ORDER_NOT_REFUNDABLE'
);

select pg_temp.expect_refund_error(
  $$select public.customer_request_refund(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000003',
    10.00, 'not_verified', 'refund-key-0005')$$,
  'PAYMENT_NOT_VERIFIED'
);

select pg_temp.expect_refund_error(
  $$select public.customer_request_refund(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000003',
    '30000000-0000-0000-0000-000000000004',
    10.00, 'currency_mismatch', 'refund-key-0006')$$,
  'PAYMENT_CURRENCY_MISMATCH'
);

select pg_temp.expect_refund_error(
  $$select public.customer_request_refund(
    '10000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    10.00, 'wrong_customer', 'refund-key-0007')$$,
  'PAYMENT_NOT_FOUND'
);

do $$
begin
  if (select count(*) from public.refund_records
      where payment_transaction_id = '30000000-0000-0000-0000-000000000001'
        and refund_status = 'requested') <> 2 then
    raise exception 'REFUND_RESERVATION_COUNT_INVALID';
  end if;
  if (select sum(amount) from public.refund_records
      where payment_transaction_id = '30000000-0000-0000-0000-000000000001'
        and refund_status in ('requested','approved','processing','succeeded')) <> 100 then
    raise exception 'REFUND_RESERVATION_TOTAL_INVALID';
  end if;
end $$;
