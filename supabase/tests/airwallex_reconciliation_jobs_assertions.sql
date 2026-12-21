create table public.payment_intents (
  id uuid primary key default gen_random_uuid(),
  payment_transaction_id uuid not null unique references public.payment_transactions(id),
  status text not null
);

do $$
declare
  v_customer uuid := '71000000-0000-0000-0000-000000000001';
  v_order uuid := '72000000-0000-0000-0000-000000000001';
  v_payment uuid;
  v_job uuid;
  v_job2 uuid;
  v_claim record;
  v_result jsonb;
  v_count integer;
  v_status text;
  v_attempt integer;
  v_next timestamptz;
begin
  insert into public.orders(id,customer_id,order_status,pricing_status,currency,grand_total)
  values(v_order,v_customer,'pending_payment','finalized','USD',19.95);
  insert into public.payment_transactions(
    order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status
  ) values(v_order,v_customer,'airwallex','pi-queue-test',19.95,'USD','processing')
  returning id into v_payment;

  insert into public.payment_intents(payment_transaction_id,status)
  values(v_payment,'created');
  if public.enqueue_airwallex_reconciliation_candidates(100) <> 1 then
    raise exception 'PAYMENT_STATUS_DRIFT_WAS_NOT_DISCOVERED';
  end if;
  select id into v_job from public.payment_reconciliation_jobs
  where payment_transaction_id=v_payment;
  v_job2 := public.enqueue_airwallex_reconciliation_job(v_payment,'MANUAL_RECOVERY');
  if v_job <> v_job2 then
    raise exception 'OPEN_RECONCILIATION_JOB_WAS_NOT_DEDUPLICATED';
  end if;

  select * into v_claim
  from public.claim_airwallex_reconciliation_jobs('worker-test-0001',5,60);
  if v_claim.job_id <> v_job or v_claim.payment_transaction_id <> v_payment
     or v_claim.attempt_count <> 1 then
    raise exception 'RECONCILIATION_JOB_NOT_CLAIMED_CORRECTLY';
  end if;

  select count(*) into v_count
  from public.claim_airwallex_reconciliation_jobs('worker-test-0002',5,60);
  if v_count <> 0 then raise exception 'PROCESSING_JOB_WAS_CLAIMED_TWICE'; end if;

  v_result := public.finish_airwallex_reconciliation_job(
    v_job,'worker-test-0001','retryable','AIRWALLEX_TEMPORARY_FAILURE'
  );
  if v_result->>'status' <> 'retryable' or (v_result->>'attempt_count')::integer <> 1 then
    raise exception 'RETRYABLE_OUTCOME_NOT_SCHEDULED: %',v_result;
  end if;
  select next_attempt_at into v_next from public.payment_reconciliation_jobs where id=v_job;
  if v_next <= now() then raise exception 'RETRY_BACKOFF_NOT_APPLIED'; end if;

  update public.payment_reconciliation_jobs set next_attempt_at=now() where id=v_job;
  select * into v_claim
  from public.claim_airwallex_reconciliation_jobs('worker-test-0003',5,60);
  if v_claim.job_id <> v_job or v_claim.attempt_count <> 2 then
    raise exception 'RETRY_ATTEMPT_COUNT_NOT_INCREMENTED';
  end if;
  v_result := public.finish_airwallex_reconciliation_job(
    v_job,'worker-test-0003','needs_review','UNKNOWN_PROVIDER_STATUS'
  );
  if v_result->>'status' <> 'needs_review' then
    raise exception 'MANUAL_REVIEW_OUTCOME_NOT_PRESERVED';
  end if;

  -- A worker that loses its lease cannot complete or mutate the job.
  v_job2 := public.enqueue_airwallex_reconciliation_job(v_payment,'SECOND_RECOVERY');
  select * into v_claim
  from public.claim_airwallex_reconciliation_jobs('worker-test-0004',5,60);
  if v_claim.job_id <> v_job2 then raise exception 'SECOND_JOB_NOT_CLAIMED'; end if;
  update public.payment_reconciliation_jobs
  set locked_until=now()-interval '1 second'
  where id=v_job2;
  begin
    perform public.finish_airwallex_reconciliation_job(
      v_job2,'worker-test-0004','completed',null
    );
    raise exception 'EXPIRED_WORKER_LEASE_WAS_ALLOWED_TO_FINISH';
  exception when sqlstate '40001' then
    null;
  end;

  -- A crashed worker's lease is reclaimed, not left stuck forever.
  perform public.claim_airwallex_reconciliation_jobs('worker-test-0005',5,60);
  select status into v_status from public.payment_reconciliation_jobs where id=v_job2;
  if v_status <> 'retryable' then raise exception 'EXPIRED_LEASE_NOT_REQUEUED'; end if;

  if has_function_privilege('anon',
       'public.enqueue_airwallex_reconciliation_job(uuid,text)','EXECUTE')
     or has_function_privilege('authenticated',
       'public.claim_airwallex_reconciliation_jobs(text,integer,integer)','EXECUTE')
     or has_function_privilege('anon',
       'public.finish_airwallex_reconciliation_job(uuid,text,text,text)','EXECUTE')
     or not has_function_privilege('service_role',
       'public.enqueue_airwallex_reconciliation_job(uuid,text)','EXECUTE')
     or not has_function_privilege('service_role',
       'public.claim_airwallex_reconciliation_jobs(text,integer,integer)','EXECUTE')
     or not has_function_privilege('service_role',
       'public.finish_airwallex_reconciliation_job(uuid,text,text,text)','EXECUTE') then
    raise exception 'RECONCILIATION_QUEUE_RPC_ACL_INVALID';
  end if;

  if has_table_privilege('anon','public.payment_reconciliation_jobs','SELECT')
     or has_table_privilege('authenticated','public.payment_reconciliation_job_events','SELECT') then
    raise exception 'CLIENT_CAN_READ_RECONCILIATION_QUEUE';
  end if;
end
$$;

select 'airwallex_reconciliation_queue_assertions_passed' as result;
