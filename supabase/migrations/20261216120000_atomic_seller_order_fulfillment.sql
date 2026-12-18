-- Serialize seller fulfillment updates per parent order.
-- Verified only in isolated PostgreSQL; production deployment requires separate approval.

create or replace function public.seller_update_order_fulfillment(
  p_seller_id uuid,
  p_order_id uuid,
  p_action text,
  p_carrier text default null,
  p_tracking_number text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders%rowtype;
  v_shipment public.order_shipments%rowtype;
  v_all_sellers_shipped boolean;
  v_order_status text;
  v_rows integer;
begin
  if p_seller_id is null or p_order_id is null then
    raise exception 'ORDER_NOT_FOUND' using errcode = 'P0002';
  end if;

  if p_action is null or p_action not in ('mark_processing', 'mark_shipped') then
    raise exception 'UNKNOWN_ACTION' using errcode = '22023';
  end if;

  if p_action = 'mark_shipped'
     and (
       nullif(btrim(coalesce(p_carrier, '')), '') is null
       or nullif(btrim(coalesce(p_tracking_number, '')), '') is null
       or length(btrim(p_carrier)) > 80
       or length(btrim(p_tracking_number)) > 120
     ) then
    raise exception 'CARRIER_AND_TRACKING_REQUIRED' using errcode = '22023';
  end if;

  -- This is the serialization point for all sellers updating one multi-seller order.
  select *
    into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found or not exists (
    select 1
    from public.order_items oi
    where oi.order_id = p_order_id
      and oi.seller_id = p_seller_id
  ) then
    raise exception 'ORDER_NOT_FOUND' using errcode = 'P0002';
  end if;

  select *
    into v_shipment
  from public.order_shipments
  where order_id = p_order_id
    and seller_id = p_seller_id
  for update;

  -- Report an immutable dispatched shipment before checking the now-shipped parent order.
  if found and v_shipment.shipment_status in ('shipped', 'delivered') then
    raise exception 'SHIPMENT_ALREADY_DISPATCHED' using errcode = 'P0001';
  end if;

  if v_order.order_status not in ('paid', 'processing') then
    raise exception 'ORDER_NOT_PAID' using errcode = 'P0001';
  end if;

  if p_action = 'mark_processing' then
    insert into public.order_shipments as existing_shipment (
      order_id, seller_id, shipment_status, updated_at
    ) values (
      p_order_id, p_seller_id, 'preparing', now()
    )
    on conflict (order_id, seller_id) do update
      set shipment_status = 'preparing',
          updated_at = now()
      where existing_shipment.shipment_status in ('preparing', 'exception');

    update public.orders
    set order_status = 'processing',
        updated_at = now()
    where id = p_order_id
      and order_status = 'paid';

    get diagnostics v_rows = row_count;
    v_order_status := case when v_rows = 1 then 'processing' else v_order.order_status end;

    return jsonb_build_object(
      'updated', true,
      'shipment_status', 'preparing',
      'order_status', v_order_status,
      'order_fully_shipped', false
    );
  end if;

  insert into public.order_shipments as existing_shipment (
    order_id, seller_id, carrier, tracking_number,
    shipment_status, shipped_at, updated_at
  ) values (
    p_order_id, p_seller_id, btrim(p_carrier), btrim(p_tracking_number),
    'shipped', now(), now()
  )
  on conflict (order_id, seller_id) do update
    set carrier = excluded.carrier,
        tracking_number = excluded.tracking_number,
        shipment_status = 'shipped',
        shipped_at = now(),
        updated_at = now()
    where existing_shipment.shipment_status in ('preparing', 'exception');

  -- Parent-order lock serializes this aggregate against another seller's shipment update.
  select coalesce(bool_and(coalesce(s.shipment_status in ('shipped', 'delivered'), false)), false)
    into v_all_sellers_shipped
  from (
    select distinct seller_id
    from public.order_items
    where order_id = p_order_id
  ) sellers
  left join public.order_shipments s
    on s.order_id = p_order_id
   and s.seller_id = sellers.seller_id;

  if v_all_sellers_shipped then
    update public.orders
    set order_status = 'shipped',
        updated_at = now()
    where id = p_order_id
      and order_status in ('paid', 'processing');
  else
    update public.orders
    set order_status = 'processing',
        updated_at = now()
    where id = p_order_id
      and order_status = 'paid';
  end if;

  get diagnostics v_rows = row_count;
  if v_rows = 0 and v_order.order_status not in ('processing', 'shipped') then
    raise exception 'ORDER_STATUS_UPDATE_FAILED' using errcode = 'P0001';
  end if;

  select order_status into v_order_status
  from public.orders
  where id = p_order_id;

  return jsonb_build_object(
    'updated', true,
    'shipment_status', 'shipped',
    'order_status', v_order_status,
    'order_fully_shipped', v_all_sellers_shipped
  );
end;
$$;

revoke all on function public.seller_update_order_fulfillment(uuid, uuid, text, text, text)
  from public, anon, authenticated;
grant execute on function public.seller_update_order_fulfillment(uuid, uuid, text, text, text)
  to service_role;

comment on function public.seller_update_order_fulfillment(uuid, uuid, text, text, text) is
  'Service-role-only atomic seller fulfillment transition. Uses an empty search_path and locks the parent order before shipment mutation and parent status aggregation.';
