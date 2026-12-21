do $$
declare
  v_customer uuid := '50000000-0000-0000-0000-000000000010';
  v_order uuid := '50000000-0000-0000-0000-000000000001';
  v_order2 uuid := '50000000-0000-0000-0000-000000000002';
  v_payment uuid;
  v_payment2 uuid;
  v_payment3 uuid;
  v_payment4 uuid;
  v_intent uuid;
  v_result jsonb;
  v_status text;
  v_order_status text;
  v_count integer;
  v_def text;
  v_tx_lock integer;
  v_order_lock integer;
  v_intent_lock integer;
  v_replay boolean;
  v_stale boolean;
  v_mismatch boolean;
begin
  v_def := pg_get_functiondef(
    'public.apply_airwallex_payment_reconciliation(uuid,text,text,text,numeric,text,timestamptz,text)'::regprocedure
  );
  v_tx_lock := strpos(v_def, 'from public.payment_transactions');
  v_order_lock := strpos(v_def, 'from public.orders');
  v_intent_lock := strpos(v_def, 'from public.payment_intents');
  if v_tx_lock = 0 or v_order_lock = 0 or v_intent_lock = 0
     or v_tx_lock > v_order_lock or v_order_lock > v_intent_lock then
    raise exception 'RECONCILIATION_LOCK_ORDER_MUST_BE_TRANSACTION_ORDER_INTENT';
  end if;

  insert into public.orders(
    id,customer_id,order_status,pricing_status,reservation_expires_at,currency,grand_total
  ) values (
    v_order,v_customer,'pending_payment','finalized',now()+interval '1 hour','USD',25
  );
  insert into public.payment_transactions(
    order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status
  ) values (
    v_order,v_customer,'airwallex','pi-reconcile-success',25,'USD','created'
  ) returning id into v_payment;
  v_intent := gen_random_uuid();
  insert into public.payment_intents(
    id,order_id,customer_id,amount,currency,provider,provider_intent_id,
    payment_transaction_id,status
  ) values (
    v_intent,v_order,v_customer,25,'USD','airwallex','pi-reconcile-success',
    v_payment,'created'
  );

  v_result := public.apply_airwallex_payment_reconciliation(
    v_payment,'pi-reconcile-success','created','SUCCEEDED',25,'USD',now(),repeat('a',64)
  );
  if v_result->>'decision' <> 'applied'
     or v_result->>'payment_status' <> 'succeeded'
     or v_result->>'order_status' <> 'paid' then
    raise exception 'RECONCILIATION_SUCCESS_NOT_APPLIED: %',v_result;
  end if;
  select payment_status into v_status from public.payment_transactions where id=v_payment;
  select status into v_status from public.payment_intents where id=v_intent;
  select order_status into v_order_status from public.orders where id=v_order;
  if v_status <> 'succeeded' or v_order_status <> 'paid' then
    raise exception 'RECONCILIATION_DID_NOT_SYNC_INTENT_AND_ORDER';
  end if;

  -- Exact snapshot replay returns the prior audit result without applying twice.
  v_result := public.apply_airwallex_payment_reconciliation(
    v_payment,'pi-reconcile-success','created','SUCCEEDED',25,'USD',now(),repeat('a',64)
  );
  if v_result->>'duplicate' <> 'true' or v_result->>'decision' <> 'applied' then
    raise exception 'RECONCILIATION_REPLAY_NOT_IDEMPOTENT: %',v_result;
  end if;

  -- A later webhook event makes an older provider snapshot ineligible.
  insert into public.orders(
    id,customer_id,order_status,pricing_status,reservation_expires_at,currency,grand_total
  ) values (
    v_order2,v_customer,'pending_payment','finalized',now()+interval '1 hour','USD',40
  );
  insert into public.payment_transactions(
    order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status
  ) values (
    v_order2,v_customer,'airwallex','pi-reconcile-stale',40,'USD','created'
  ) returning id into v_payment2;
  insert into public.payment_intents(
    id,order_id,customer_id,amount,currency,provider,provider_intent_id,
    payment_transaction_id,status
  ) values (
    gen_random_uuid(),v_order2,v_customer,40,'USD','airwallex','pi-reconcile-stale',
    v_payment2,'created'
  );
  insert into public.payment_provider_events(
    provider,provider_event_id,provider_payment_id,payment_transaction_id,
    event_type,resulting_payment_status,amount,currency,payload_sha256,provider_occurred_at
  ) values (
    'airwallex','evt-newer-than-snapshot','pi-reconcile-stale',v_payment2,
    'payment_intent.pending','processing',40,'USD',repeat('b',64),now()+interval '1 minute'
  );
  v_result := public.apply_airwallex_payment_reconciliation(
    v_payment2,'pi-reconcile-stale','created','SUCCEEDED',40,'USD',now(),repeat('c',64)
  );
  if v_result->>'decision' <> 'noop'
     or v_result->>'reason' <> 'STALE_PROVIDER_SNAPSHOT' then
    raise exception 'STALE_RECONCILIATION_SNAPSHOT_WAS_NOT_REJECTED: %',v_result;
  end if;
  select payment_status into v_status from public.payment_transactions where id=v_payment2;
  if v_status <> 'created' then raise exception 'STALE_SNAPSHOT_CHANGED_PAYMENT_STATE'; end if;

  -- Amount mismatch is audited for review and cannot mark an order paid.
  insert into public.payment_transactions(
    order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status
  ) values (
    v_order2,v_customer,'airwallex','pi-reconcile-mismatch',40,'USD','created'
  ) returning id into v_payment3;
  insert into public.payment_intents(
    id,order_id,customer_id,amount,currency,provider,provider_intent_id,
    payment_transaction_id,status
  ) values (
    gen_random_uuid(),v_order2,v_customer,40,'USD','airwallex','pi-reconcile-mismatch',
    v_payment3,'created'
  );
  v_result := public.apply_airwallex_payment_reconciliation(
    v_payment3,'pi-reconcile-mismatch','created','SUCCEEDED',39,'USD',now(),repeat('d',64)
  );
  if v_result->>'decision' <> 'review'
     or v_result->>'reason' <> 'AMOUNT_OR_CURRENCY_MISMATCH' then
    raise exception 'AMOUNT_MISMATCH_NOT_QUARANTINED: %',v_result;
  end if;
  select payment_status into v_status from public.payment_transactions where id=v_payment3;
  if v_status <> 'created' then raise exception 'AMOUNT_MISMATCH_CHANGED_PAYMENT_STATE'; end if;

  -- A successful capture after reservation expiry is recorded but quarantines the order.
  update public.orders
  set reservation_expires_at=now()-interval '1 minute'
  where id=v_order2;
  insert into public.payment_transactions(
    order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status
  ) values (
    v_order2,v_customer,'airwallex','pi-reconcile-disputed',40,'USD','created'
  ) returning id into v_payment4;
  insert into public.payment_intents(
    id,order_id,customer_id,amount,currency,provider,provider_intent_id,
    payment_transaction_id,status
  ) values (
    gen_random_uuid(),v_order2,v_customer,40,'USD','airwallex','pi-reconcile-disputed',
    v_payment4,'created'
  );
  v_result := public.apply_airwallex_payment_reconciliation(
    v_payment4,'pi-reconcile-disputed','created','SUCCEEDED',40,'USD',now(),repeat('e',64)
  );
  if v_result->>'payment_status' <> 'succeeded'
     or v_result->>'order_status' <> 'disputed' then
    raise exception 'LATE_CAPTURE_NOT_QUARANTINED: %',v_result;
  end if;

  select count(*) into v_count
  from public.payment_reconciliation_audits;
  if v_count <> 4 then
    raise exception 'EXPECTED_FOUR_SANITIZED_AUDIT_ROWS_GOT_%',v_count;
  end if;

  if has_function_privilege('anon',
       'public.apply_airwallex_payment_reconciliation(uuid,text,text,text,numeric,text,timestamptz,text)', 'EXECUTE')
     or has_function_privilege('authenticated',
       'public.apply_airwallex_payment_reconciliation(uuid,text,text,text,numeric,text,timestamptz,text)', 'EXECUTE')
     or not has_function_privilege('service_role',
       'public.apply_airwallex_payment_reconciliation(uuid,text,text,text,numeric,text,timestamptz,text)', 'EXECUTE') then
    raise exception 'RECONCILIATION_RPC_ACL_IS_NOT_SERVICE_ROLE_ONLY';
  end if;

  if has_table_privilege('anon','public.payment_reconciliation_audits','SELECT')
     or has_table_privilege('authenticated','public.payment_reconciliation_audits','SELECT') then
    raise exception 'CLIENT_CAN_READ_RECONCILIATION_AUDIT_LEDGER';
  end if;
end
$$;
