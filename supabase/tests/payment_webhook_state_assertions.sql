do $$
declare
  v_customer uuid := gen_random_uuid();
  v_order uuid := gen_random_uuid();
  v_payment uuid;
  v_result jsonb;
  v_status text;
  v_def text;
  v_payment_lock integer;
  v_order_lock integer;
begin
  v_def := pg_get_functiondef(
    'public.apply_verified_payment_provider_event(text,text,text,text,text,numeric,text,text,timestamptz)'::regprocedure
  );
  v_payment_lock := strpos(v_def, 'from public.payment_transactions');
  v_order_lock := strpos(v_def, 'from public.orders');
  if v_payment_lock = 0 or v_order_lock = 0 or v_payment_lock > v_order_lock then
    raise exception 'WEBHOOK_LOCK_ORDER_MUST_BE_PAYMENT_THEN_ORDER';
  end if;

  insert into public.orders(id,customer_id,order_status,pricing_status,reservation_expires_at,currency,grand_total)
  values(v_order,v_customer,'pending_payment','finalized',now()+interval '1 hour','USD',25);
  insert into public.payment_transactions(order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status)
  values(v_order,v_customer,'airwallex','pay-terminal-test',25,'USD','created')
  returning id into v_payment;

  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-failed','pay-terminal-test','payment_intent.failed','failed',25,'USD',repeat('a',64),now()
  );
  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-late-processing','pay-terminal-test','payment_intent.pending','processing',25,'USD',repeat('b',64),now()-interval '1 minute'
  );
  select payment_status into v_status from public.payment_transactions where id=v_payment;
  if v_status <> 'failed' then raise exception 'late processing reopened failed payment: %',v_status; end if;

  update public.payment_transactions set payment_status='created' where id=v_payment;
  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-processing','pay-terminal-test','payment_intent.pending','processing',25,'USD',repeat('c',64),now()
  );
  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-late-action','pay-terminal-test','payment_intent.requires_customer_action','requires_action',25,'USD',repeat('d',64),now()-interval '1 minute'
  );
  select payment_status into v_status from public.payment_transactions where id=v_payment;
  if v_status <> 'processing' then raise exception 'late requires_action regressed processing: %',v_status; end if;

  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-success','pay-terminal-test','payment_intent.succeeded','succeeded',25,'USD',repeat('e',64),now()
  );
  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-late-cancel','pay-terminal-test','payment_intent.cancelled','cancelled',25,'USD',repeat('f',64),now()-interval '1 minute'
  );
  select payment_status into v_status from public.payment_transactions where id=v_payment;
  if v_status <> 'succeeded' then raise exception 'late cancellation downgraded capture: %',v_status; end if;
end $$;


-- A provider event ID is idempotent only for the exact same payload and payment.
do $$
declare
  v_customer uuid := gen_random_uuid();
  v_order uuid := gen_random_uuid();
  v_payment uuid;
  v_result jsonb;
  v_status text;
  v_order_status text;
  v_conflict_seen boolean := false;
  v_amount_mismatch_seen boolean := false;
begin
  insert into public.orders(id,customer_id,order_status,pricing_status,reservation_expires_at,currency,grand_total)
  values(v_order,v_customer,'pending_payment','finalized',now()+interval '1 hour','USD',25);

  insert into public.payment_transactions(order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status)
  values(v_order,v_customer,'airwallex','pay-idempotency-test',25,'USD','created')
  returning id into v_payment;

  v_result := public.apply_verified_payment_provider_event(
    'airwallex','evt-idempotent','pay-idempotency-test','payment_intent.pending',
    'processing',25,'USD',repeat('1',64),now()
  );
  if coalesce((v_result->>'duplicate')::boolean,true) then
    raise exception 'first provider event must not be marked duplicate';
  end if;

  v_result := public.apply_verified_payment_provider_event(
    'airwallex','evt-idempotent','pay-idempotency-test','payment_intent.pending',
    'processing',25,'USD',repeat('1',64),now()
  );
  if coalesce((v_result->>'duplicate')::boolean,false) is not true then
    raise exception 'replayed provider event was not marked duplicate';
  end if;

  begin
    perform public.apply_verified_payment_provider_event(
      'airwallex','evt-idempotent','pay-idempotency-test','payment_intent.succeeded',
      'succeeded',25,'USD',repeat('2',64),now()
    );
  exception when others then
    if sqlerrm like '%PAYMENT_EVENT_IDEMPOTENCY_CONFLICT%' then
      v_conflict_seen := true;
    else
      raise;
    end if;
  end;
  if not v_conflict_seen then
    raise exception 'same provider event ID with different payload was accepted';
  end if;

  begin
    perform public.apply_verified_payment_provider_event(
      'airwallex','evt-wrong-amount','pay-idempotency-test','payment_intent.succeeded',
      'succeeded',24,'USD',repeat('3',64),now()
    );
  exception when others then
    if sqlerrm like '%PAYMENT_AMOUNT_OR_CURRENCY_MISMATCH%' then
      v_amount_mismatch_seen := true;
    else
      raise;
    end if;
  end;
  if not v_amount_mismatch_seen then
    raise exception 'provider event with a mismatched amount was accepted';
  end if;

  -- A verified capture that does not match the finalized order total is recorded,
  -- but must never silently transition the order to paid.
  update public.orders set grand_total=24 where id=v_order;
  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-capture-total-mismatch','pay-idempotency-test','payment_intent.succeeded',
    'succeeded',25,'USD',repeat('4',64),now()
  );
  select payment_status into v_status from public.payment_transactions where id=v_payment;
  select order_status into v_order_status from public.orders where id=v_order;
  if v_status <> 'succeeded' or v_order_status <> 'disputed' then
    raise exception 'mismatched capture was not quarantined: payment %, order %',
      v_status, v_order_status;
  end if;
end $$;


-- Exercise the remaining terminal-state and event-identity edges.
do $$
declare
  v_customer uuid := gen_random_uuid();
  v_order uuid := gen_random_uuid();
  v_order2 uuid := gen_random_uuid();
  v_payment uuid;
  v_payment2 uuid;
  v_status text;
  v_conflict_seen boolean := false;
  v_currency_mismatch_seen boolean := false;
  v_event_count integer;
begin
  insert into public.orders(id,customer_id,order_status,pricing_status,reservation_expires_at,currency,grand_total)
  values
    (v_order,v_customer,'pending_payment','finalized',now()+interval '1 hour','USD',40),
    (v_order2,v_customer,'pending_payment','finalized',now()+interval '1 hour','USD',40);

  insert into public.payment_transactions(order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status)
  values(v_order,v_customer,'airwallex','pay-cancel-terminal',40,'USD','created')
  returning id into v_payment;
  insert into public.payment_transactions(order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status)
  values(v_order2,v_customer,'airwallex','pay-event-identity-other',40,'USD','created')
  returning id into v_payment2;

  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-cancel-terminal','pay-cancel-terminal','payment_intent.cancelled',
    'cancelled',40,'USD',repeat('a',64),now()
  );
  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-cancel-late-processing','pay-cancel-terminal','payment_intent.pending',
    'processing',40,'USD',repeat('b',64),now()-interval '1 minute'
  );
  select payment_status into v_status from public.payment_transactions where id=v_payment;
  if v_status <> 'cancelled' then
    raise exception 'late processing reopened cancelled payment: %',v_status;
  end if;

  -- Reusing one provider event ID against a different payment is never a duplicate.
  begin
    perform public.apply_verified_payment_provider_event(
      'airwallex','evt-cancel-terminal','pay-event-identity-other','payment_intent.cancelled',
      'cancelled',40,'USD',repeat('a',64),now()
    );
  exception when others then
    if sqlerrm like '%PAYMENT_EVENT_IDEMPOTENCY_CONFLICT%' then
      v_conflict_seen := true;
    else
      raise;
    end if;
  end;
  if not v_conflict_seen then
    raise exception 'provider event ID was accepted for a different payment';
  end if;

  select count(*) into v_event_count
  from public.payment_provider_events
  where provider='airwallex' and provider_event_id='evt-cancel-terminal';
  if v_event_count <> 1 then
    raise exception 'event identity conflict changed ledger row count: %',v_event_count;
  end if;

  begin
    perform public.apply_verified_payment_provider_event(
      'airwallex','evt-wrong-currency','pay-event-identity-other','payment_intent.succeeded',
      'succeeded',40,'EUR',repeat('c',64),now()
    );
  exception when others then
    if sqlerrm like '%PAYMENT_AMOUNT_OR_CURRENCY_MISMATCH%' then
      v_currency_mismatch_seen := true;
    else
      raise;
    end if;
  end;
  if not v_currency_mismatch_seen then
    raise exception 'provider event with mismatched currency was accepted';
  end if;

  -- Neither failure nor cancellation may downgrade a verified capture.
  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-capture-terminal','pay-event-identity-other','payment_intent.succeeded',
    'succeeded',40,'USD',repeat('d',64),now()
  );
  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-capture-late-failed','pay-event-identity-other','payment_intent.failed',
    'failed',40,'USD',repeat('e',64),now()-interval '1 minute'
  );
  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-capture-late-cancelled','pay-event-identity-other','payment_intent.cancelled',
    'cancelled',40,'USD',repeat('f',64),now()-interval '2 minutes'
  );
  select payment_status into v_status from public.payment_transactions where id=v_payment2;
  if v_status <> 'succeeded' then
    raise exception 'late failure/cancellation downgraded verified capture: %',v_status;
  end if;
end $$;
