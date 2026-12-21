-- Verify idempotency, exact reference/money matching, safe state transitions and service-only ACL.
do $$
declare
  v_fn oid := 'public.apply_verified_refund_provider_event(text,text,text,text,text,text,numeric,text,text,timestamptz)'::regprocedure;
  v_result jsonb;
  v_duplicate jsonb;
  v_refund public.refund_records%rowtype;
begin
  if not (select prosecdef from pg_proc where oid = v_fn) then
    raise exception 'REFUND_EVENT_RPC_NOT_SECURITY_DEFINER';
  end if;
  if not (select proconfig @> array['search_path=""'] from pg_proc where oid = v_fn) then
    raise exception 'REFUND_EVENT_RPC_SEARCH_PATH_NOT_EMPTY';
  end if;
  if has_function_privilege('anon', v_fn, 'EXECUTE')
     or has_function_privilege('authenticated', v_fn, 'EXECUTE')
     or not has_function_privilege('service_role', v_fn, 'EXECUTE') then
    raise exception 'REFUND_EVENT_RPC_ACL_INVALID';
  end if;
  if has_table_privilege('authenticated','public.refund_provider_events','SELECT')
     or has_table_privilege('authenticated','public.refund_provider_events','INSERT') then
    raise exception 'REFUND_PROVIDER_EVENTS_EXPOSED_TO_CLIENT';
  end if;

  v_result := public.apply_verified_refund_provider_event(
    'airwallex','evt_001','rfd_123','int_123','refund.accepted','ACCEPTED',
    25,'USD',repeat('a',64),'2026-12-21T10:00:00Z'
  );
  if v_result->>'processing_result' is distinct from 'applied'
     or v_result->>'refund_status' is distinct from 'processing' then
    raise exception 'ACCEPTED_EVENT_NOT_APPLIED: %', v_result;
  end if;

  v_duplicate := public.apply_verified_refund_provider_event(
    'airwallex','evt_001','rfd_123','int_123','refund.accepted','ACCEPTED',
    25,'USD',repeat('a',64),'2026-12-21T10:00:00Z'
  );
  if v_duplicate->>'duplicate' is distinct from 'true' then
    raise exception 'DUPLICATE_EVENT_NOT_DETECTED: %', v_duplicate;
  end if;

  v_result := public.apply_verified_refund_provider_event(
    'airwallex','evt_002','rfd_123','int_123','refund.settled','SETTLED',
    25,'USD',repeat('b',64),'2026-12-21T10:02:00Z'
  );
  if v_result->>'refund_status' is distinct from 'succeeded' then
    raise exception 'SETTLED_EVENT_DID_NOT_SUCCEED: %', v_result;
  end if;
  select * into v_refund from public.refund_records
  where id = '40000000-0000-0000-0000-000000000001';
  if v_refund.refund_status is distinct from 'succeeded'
     or v_refund.last_provider_occurred_at is distinct from '2026-12-21T10:02:00Z'::timestamptz then
    raise exception 'SETTLED_STATE_NOT_PERSISTED: status=%, occurred=%',
      v_refund.refund_status, v_refund.last_provider_occurred_at;
  end if;

  v_result := public.apply_verified_refund_provider_event(
    'airwallex','evt_003','rfd_123','int_123','refund.received','RECEIVED',
    25,'USD',repeat('c',64),'2026-12-21T10:01:00Z'
  );
  if v_result->>'processing_result' is distinct from 'stale' then
    raise exception 'STALE_EVENT_NOT_IGNORED: %', v_result;
  end if;

  select * into v_refund from public.refund_records
  where id = '40000000-0000-0000-0000-000000000001';
  if v_refund.refund_status <> 'succeeded' then
    raise exception 'STALE_EVENT_REGRESSED_TERMINAL_STATE: status=%, occurred=%', v_refund.refund_status, v_refund.last_provider_occurred_at;
  end if;
end $$;

select public.apply_verified_refund_provider_event(
  'airwallex','evt_004','rfd_456','int_123','refund.accepted','ACCEPTED',
  15,'USD',repeat('d',64),'2026-12-21T10:03:00Z'
);

do $$
begin
  if (select refund_status from public.refund_records
      where id = '40000000-0000-0000-0000-000000000002') <> 'needs_review' then
    raise exception 'UNAPPROVED_REFUND_EVENT_NOT_ROUTED_TO_REVIEW';
  end if;
end $$;

select public.apply_verified_refund_provider_event(
  'airwallex','evt_005','rfd_789','int_456','refund.accepted','ACCEPTED',
  11,'USD',repeat('e',64),'2026-12-21T10:04:00Z'
);

do $$
begin
  if (select refund_status from public.refund_records
      where id = '40000000-0000-0000-0000-000000000003') <> 'needs_review' then
    raise exception 'AMOUNT_MISMATCH_NOT_ROUTED_TO_REVIEW';
  end if;
end $$;

select public.apply_verified_refund_provider_event(
  'airwallex','evt_006','rfd_unlinked','int_123','refund.accepted','ACCEPTED',
  9,'USD',repeat('f',64),'2026-12-21T10:05:00Z'
);

do $$
begin
  if not exists (select 1 from public.refund_provider_events
      where provider_event_id = 'evt_006'
        and processing_result = 'unmatched_refund'
        and refund_record_id is null) then
    raise exception 'UNMATCHED_REFUND_EVENT_NOT_RECORDED';
  end if;
  if (select count(*) from public.refund_provider_events) <> 6 then
    raise exception 'REFUND_PROVIDER_EVENT_LEDGER_COUNT_INVALID';
  end if;
end $$;

create or replace function pg_temp.expect_refund_event_error(p_sql text, p_expected text)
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

select pg_temp.expect_refund_event_error(
  $$select public.apply_verified_refund_provider_event(
    'airwallex','evt_001','rfd_123','int_123','refund.accepted','ACCEPTED',
    25,'USD',repeat('9',64),'2026-12-21T10:06:00Z')$$,
  'REFUND_EVENT_IDEMPOTENCY_CONFLICT'
);
