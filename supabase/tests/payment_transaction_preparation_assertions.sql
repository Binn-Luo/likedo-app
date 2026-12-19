-- The preparation RPC must create only a local ledger row and link it idempotently.
insert into public.orders (
  id, customer_id, order_status, pricing_status, reservation_expires_at,
  currency, grand_total
) values (
  '40000000-0000-0000-0000-000000000001',
  '40000000-0000-0000-0000-000000000010',
  'pending_payment', 'finalized', now() + interval '20 minutes',
  'KWD', 10.1234
);
insert into public.payment_intents (
  id, order_id, customer_id, amount, currency, idempotency_key, expires_at
) values (
  '40000000-0000-0000-0000-000000000002',
  '40000000-0000-0000-0000-000000000001',
  '40000000-0000-0000-0000-000000000010',
  10.1234, 'KWD', 'payment-intent-test-0001', now() + interval '20 minutes'
);

do $$
declare
  v_first jsonb;
  v_second jsonb;
  v_transaction_id uuid;
begin
  v_first := public.prepare_payment_transaction_for_intent(
    '40000000-0000-0000-0000-000000000002', 'airwallex'
  );
  v_second := public.prepare_payment_transaction_for_intent(
    '40000000-0000-0000-0000-000000000002', 'airwallex'
  );

  v_transaction_id := (v_first->>'payment_transaction_id')::uuid;
  if v_first->>'linked' <> 'true'
     or v_first->>'reused' <> 'false'
     or v_second->>'reused' <> 'true'
     or (v_second->>'payment_transaction_id')::uuid <> v_transaction_id then
    raise exception 'PAYMENT_TRANSACTION_PREPARATION_IDEMPOTENCY_FAILED';
  end if;

  if (select count(*) from public.payment_transactions) <> 1
     or (select payment_transaction_id from public.payment_intents
         where id = '40000000-0000-0000-0000-000000000002') <> v_transaction_id then
    raise exception 'PAYMENT_TRANSACTION_PREPARATION_LINK_FAILED';
  end if;

  if (select amount from public.payment_transactions where id = v_transaction_id) <> 10.1234
     or (select provider_payment_id from public.payment_transactions where id = v_transaction_id) is not null
     or (select payment_status from public.payment_transactions where id = v_transaction_id) <> 'created' then
    raise exception 'PAYMENT_TRANSACTION_PREPARATION_CREATED_EXTERNAL_STATE';
  end if;
end
$$;

-- A provider mismatch must fail closed without changing the existing transaction.
do $$
begin
  begin
    perform public.prepare_payment_transaction_for_intent(
      '40000000-0000-0000-0000-000000000002', 'other_provider'
    );
    raise exception 'EXPECTED_PROVIDER_MISMATCH_NOT_RAISED';
  exception when others then
    if sqlerrm = 'EXPECTED_PROVIDER_MISMATCH_NOT_RAISED' then raise; end if;
    if sqlerrm <> 'PAYMENT_TRANSACTION_IDEMPOTENCY_CONFLICT' then raise; end if;
  end;
end
$$;

-- An expired reservation cannot prepare a new provider transaction.
insert into public.orders (
  id, customer_id, order_status, pricing_status, reservation_expires_at,
  currency, grand_total
) values (
  '40000000-0000-0000-0000-000000000003',
  '40000000-0000-0000-0000-000000000010',
  'pending_payment', 'finalized', now() - interval '1 minute',
  'USD', 25.00
);
insert into public.payment_intents (
  id, order_id, customer_id, amount, currency, idempotency_key, expires_at
) values (
  '40000000-0000-0000-0000-000000000004',
  '40000000-0000-0000-0000-000000000003',
  '40000000-0000-0000-0000-000000000010',
  25.00, 'USD', 'payment-intent-test-0002', now() - interval '1 minute'
);

do $$
begin
  begin
    perform public.prepare_payment_transaction_for_intent(
      '40000000-0000-0000-0000-000000000004', 'airwallex'
    );
    raise exception 'EXPECTED_EXPIRED_ORDER_NOT_RAISED';
  exception when others then
    if sqlerrm = 'EXPECTED_EXPIRED_ORDER_NOT_RAISED' then raise; end if;
    if sqlerrm <> 'PAYMENT_INTENT_NOT_ACTIVE' then raise; end if;
  end;
end
$$;

do $$1begin
  if has_function_privilege('anon',
       'public.prepare_payment_transaction_for_intent(uuid,text)', 'EXECUTE') then
    raise exception 'ANON_CAN_PREPARE_PAYMENT_TRANSACTION';
  end if;
  if has_function_privilege('authenticated',
       'public.prepare_payment_transaction_for_intent(uuid,text)', 'EXECUTE') then
    raise exception 'AUTHENTICATED_CAN_PREPARE_PAYMENT_TRANSACTION';
  end if;
  if not has_function_privilege('service_role',
       'public.prepare_payment_transaction_for_intent(uuid,text)', 'EXECUTE') then
    raise exception 'SERVICE_ROLE_CANNOT_PREPARE_PAYMENT_TRANSACTION';
  end if;
end
$$;
