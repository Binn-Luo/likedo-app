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
