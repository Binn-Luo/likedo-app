-- Validate separate provider PaymentAttempts, retry behavior and stale-event safety.
do $$
declare
  v_customer uuid := gen_random_uuid();
  v_order uuid := gen_random_uuid();
  v_payment uuid;
  v_result jsonb;
  v_attempt1 uuid;
  v_attempt2 uuid;
  v_status text;
  v_payment_status text;
  v_attempt_count integer;
  v_event_count integer;
  v_conflict_seen boolean := false;
begin
  insert into public.orders(
    id,customer_id,order_status,pricing_status,reservation_expires_at,currency,grand_total
  ) values (
    v_order,v_customer,'pending_payment','finalized',now()+interval '1 hour','USD',125
  );

  insert into public.payment_transactions(
    order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status
  ) values (
    v_order,v_customer,'airwallex','int-retry-test',125,'USD','created'
  ) returning id into v_payment;

  -- Attempt 1 fails. The parent PaymentIntent transaction must remain retryable.
  v_result := public.apply_verified_payment_attempt_event(
    'airwallex','evt-attempt-1-failed','int-retry-test','att-retry-1',
    'payment_attempt.authorization_failed','authorization_failed',
    125,'USD',repeat('a',64),now(),'authorization_failed'
  );
  v_attempt1 := (v_result->>'payment_attempt_id')::uuid;
  if (v_result->>'attempt_number')::integer <> 1
     or v_result->>'attempt_status' <> 'authorization_failed' then
    raise exception 'first failed attempt was not recorded correctly: %',v_result;
  end if;

  select payment_status into v_payment_status
  from public.payment_transactions where id=v_payment;
  if v_payment_status <> 'created' then
    raise exception 'failed attempt incorrectly terminally changed PaymentIntent transaction: %',v_payment_status;
  end if;

  -- Attempt 2 is created under the same PaymentIntent, not as a second local transaction.
  v_result := public.apply_verified_payment_attempt_event(
    'airwallex','evt-attempt-2-pending','int-retry-test','att-retry-2',
    'payment_attempt.pending_authorization','pending_authorization',
    125,'USD',repeat('b',64),now()+interval '2 seconds',null
  );
  v_attempt2 := (v_result->>'payment_attempt_id')::uuid;
  if (v_result->>'attempt_number')::integer <> 2
     or v_result->>'attempt_status' <> 'pending_authorization' then
    raise exception 'second attempt did not receive the next sequence: %',v_result;
  end if;

  select count(*) into v_attempt_count
  from public.payment_attempts where payment_transaction_id=v_payment;
  if v_attempt_count <> 2 then
    raise exception 'retry created unexpected number of attempts: %',v_attempt_count;
  end if;

  select count(*) into v_attempt_count
  from public.payment_transactions
  where order_id=v_order and provider='airwallex' and provider_payment_id='int-retry-test';
  if v_attempt_count <> 1 then
    raise exception 'retry created a duplicate local PaymentIntent transaction: %',v_attempt_count;
  end if;

  -- A delayed event from attempt 2 must be retained but must not regress its state.
  v_result := public.apply_verified_payment_attempt_event(
    'airwallex','evt-attempt-2-stale-received','int-retry-test','att-retry-2',
    'payment_attempt.received','received',
    125,'USD',repeat('c',64),now()+interval '1 second',null
  );
  if coalesce((v_result->>'applied')::boolean,true) then
    raise exception 'stale attempt event was applied: %',v_result;
  end if;
  if v_result->>'attempt_status' <> 'pending_authorization' then
    raise exception 'stale event regressed attempt state: %',v_result;
  end if;

  -- Duplicate delivery is idempotent and does not create another event or attempt.
  v_result := public.apply_verified_payment_attempt_event(
    'airwallex','evt-attempt-2-pending','int-retry-test','att-retry-2',
    'payment_attempt.pending_authorization','pending_authorization',
    125,'USD',repeat('b',64),now()+interval '2 seconds',null
  );
  if coalesce((v_result->>'duplicate')::boolean,false) is not true then
    raise exception 'duplicate attempt event was not acknowledged idempotently: %',v_result;
  end if;

  -- Same provider event ID cannot be reused with a different payload.
  begin
    perform public.apply_verified_payment_attempt_event(
      'airwallex','evt-attempt-2-pending','int-retry-test','att-retry-2',
      'payment_attempt.authorized','authorized',
      125,'USD',repeat('d',64),now()+interval '3 seconds',null
    );
  exception when others then
    if sqlerrm like '%PAYMENT_EVENT_IDEMPOTENCY_CONFLICT%' then
      v_conflict_seen := true;
    else
      raise;
    end if;
  end;
  if not v_conflict_seen then
    raise exception 'attempt event ID with changed payload was accepted';
  end if;

  -- The successful PaymentIntent webhook, not a failed attempt event, changes the
  -- authoritative transaction and order state.
  perform public.apply_verified_payment_provider_event(
    'airwallex','evt-intent-success','int-retry-test','payment_intent.succeeded',
    'succeeded',125,'USD',repeat('e',64),now()+interval '4 seconds'
  );

  -- A delayed failure from the same attempt is retained without downgrading its
  -- later pending state or the captured parent PaymentIntent transaction.
  v_result := public.apply_verified_payment_attempt_event(
    'airwallex','evt-attempt-2-late-failed','int-retry-test','att-retry-2',
    'payment_attempt.authorization_failed','authorization_failed',
    125,'USD',repeat('f',64),now()+interval '1 second','authorization_failed'
  );
  if coalesce((v_result->>'applied')::boolean,true) then
    raise exception 'late failed attempt event was applied: %',v_result;
  end if;

  select status into v_status from public.payment_attempts where id=v_attempt2;
  if v_status <> 'pending_authorization' then
    raise exception 'late failed attempt regressed current attempt: %',v_status;
  end if;

  select payment_status into v_payment_status
  from public.payment_transactions where id=v_payment;
  if v_payment_status <> 'succeeded' then
    raise exception 'attempt event downgraded successful PaymentIntent: %',v_payment_status;
  end if;

  select count(*) into v_event_count
  from public.payment_provider_events
  where provider='airwallex' and provider_event_id='evt-attempt-2-pending';
  if v_event_count <> 1 then
    raise exception 'duplicate event created duplicate ledger rows: %',v_event_count;
  end if;

  -- Failure details are normalized, not copied verbatim from provider payloads.
  select failure_message into v_status
  from public.payment_attempts where id=v_attempt1;
  if v_status <> 'Payment was declined. Try another payment method.' then
    raise exception 'failure message was not normalized: %',v_status;
  end if;
end $$;
