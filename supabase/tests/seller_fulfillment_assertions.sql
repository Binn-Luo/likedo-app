-- Behavioral and privilege assertions for seller_update_order_fulfillment.
do $$
declare
  v_result jsonb;
  v_error text;
begin
  if not exists (
    select 1 from pg_proc
    where oid = 'public.seller_update_order_fulfillment(uuid,uuid,text,text,text)'::regprocedure
      and prosecdef
      and proconfig @> array['search_path=""']
  ) then
    raise exception 'SELLER_FULFILLMENT_SEARCH_PATH_NOT_EMPTY';
  end if;
  if has_function_privilege('anon','public.seller_update_order_fulfillment(uuid,uuid,text,text,text)','EXECUTE')
     or has_function_privilege('authenticated','public.seller_update_order_fulfillment(uuid,uuid,text,text,text)','EXECUTE')
     or not has_function_privilege('service_role','public.seller_update_order_fulfillment(uuid,uuid,text,text,text)','EXECUTE') then
    raise exception 'SELLER_FULFILLMENT_EXECUTE_ACL_INVALID';
  end if;

  -- Null action must be rejected rather than falling through to mark_shipped.
  begin
    perform public.seller_update_order_fulfillment(
      '20000000-0000-0000-0000-000000000002',
      '40000000-0000-0000-0000-000000000004',
      null, null, null
    );
    raise exception 'EXPECTED_NULL_ACTION_NOT_RAISED';
  exception when others then
    get stacked diagnostics v_error = message_text;
    if v_error <> 'UNKNOWN_ACTION' then raise; end if;
  end;
  if exists (select 1 from public.order_shipments where order_id='40000000-0000-0000-0000-000000000004') then
    raise exception 'NULL_ACTION_CREATED_SHIPMENT';
  end if;

  -- A seller cannot mutate another seller's order shipment.
  begin
    perform public.seller_update_order_fulfillment(
      '30000000-0000-0000-0000-000000000003',
      '50000000-0000-0000-0000-000000000005',
      'mark_processing', null, null
    );
    raise exception 'EXPECTED_UNAUTHORIZED_SELLER_NOT_RAISED';
  exception when others then
    get stacked diagnostics v_error = message_text;
    if v_error <> 'ORDER_NOT_FOUND' then raise; end if;
  end;
  if exists (select 1 from public.order_shipments where order_id='50000000-0000-0000-0000-000000000005') then
    raise exception 'UNAUTHORIZED_SELLER_CREATED_SHIPMENT';
  end if;

  -- Unpaid orders cannot enter fulfillment.
  begin
    perform public.seller_update_order_fulfillment(
      '20000000-0000-0000-0000-000000000002',
      '50000000-0000-0000-0000-000000000005',
      'mark_processing', null, null
    );
    raise exception 'EXPECTED_UNPAID_ORDER_NOT_RAISED';
  exception when others then
    get stacked diagnostics v_error = message_text;
    if v_error <> 'ORDER_NOT_PAID' then raise; end if;
  end;

  -- Carrier and tracking are mandatory and bounded before any write.
  begin
    perform public.seller_update_order_fulfillment(
      '20000000-0000-0000-0000-000000000002',
      '40000000-0000-0000-0000-000000000004',
      'mark_shipped', ' ', 'TRACK-1'
    );
    raise exception 'EXPECTED_CARRIER_REQUIRED_NOT_RAISED';
  exception when others then
    get stacked diagnostics v_error = message_text;
    if v_error <> 'CARRIER_AND_TRACKING_REQUIRED' then raise; end if;
  end;
  if exists (select 1 from public.order_shipments where order_id='40000000-0000-0000-0000-000000000004') then
    raise exception 'INVALID_SHIPMENT_REQUEST_WROTE_DATA';
  end if;

  -- First seller ships: parent remains processing because the second seller is outstanding.
  v_result := public.seller_update_order_fulfillment(
    '20000000-0000-0000-0000-000000000002',
    '40000000-0000-0000-0000-000000000004',
    'mark_shipped', 'Carrier A', 'TRACK-A'
  );
  if v_result->>'order_status' <> 'processing'
     or v_result->>'order_fully_shipped' <> 'false'
     or (select order_status from public.orders where id='40000000-0000-0000-0000-000000000004') <> 'processing' then
    raise exception 'PARTIAL_SELLER_SHIPMENT_TRANSITION_FAILED';
  end if;

  -- Second seller ships: only now may the parent become shipped.
  v_result := public.seller_update_order_fulfillment(
    '30000000-0000-0000-0000-000000000003',
    '40000000-0000-0000-0000-000000000004',
    'mark_shipped', 'Carrier B', 'TRACK-B'
  );
  if v_result->>'order_status' <> 'shipped'
     or v_result->>'order_fully_shipped' <> 'true'
     or (select count(*) from public.order_shipments where order_id='40000000-0000-0000-0000-000000000004' and shipment_status='shipped') <> 2 then
    raise exception 'ALL_SELLER_SHIPMENT_TRANSITION_FAILED';
  end if;

  -- A dispatched shipment cannot be silently rewritten.
  begin
    perform public.seller_update_order_fulfillment(
      '20000000-0000-0000-0000-000000000002',
      '40000000-0000-0000-0000-000000000004',
      'mark_shipped', 'Carrier C', 'TRACK-C'
    );
    raise exception 'EXPECTED_ALREADY_DISPATCHED_NOT_RAISED';
  exception when others then
    get stacked diagnostics v_error = message_text;
    if v_error <> 'SHIPMENT_ALREADY_DISPATCHED' then raise; end if;
  end;
  if (select tracking_number from public.order_shipments where order_id='40000000-0000-0000-0000-000000000004' and seller_id='20000000-0000-0000-0000-000000000002') <> 'TRACK-A' then
    raise exception 'DISPATCHED_TRACKING_WAS_OVERWRITTEN';
  end if;

  -- Mark-processing is idempotent for a seller's preparing shipment.
  v_result := public.seller_update_order_fulfillment(
    '20000000-0000-0000-0000-000000000002',
    '60000000-0000-0000-0000-000000000006',
    'mark_processing', null, null
  );
  if v_result->>'shipment_status' <> 'preparing'
     or (select count(*) from public.order_shipments where order_id='60000000-0000-0000-0000-000000000006') <> 1 then
    raise exception 'MARK_PROCESSING_TRANSITION_FAILED';
  end if;
end;
$$;

select 'seller_fulfillment_assertions_passed' as result;
