create or replace function public.create_order_return_request(
  p_customer_id uuid,
  p_order_item_id uuid,
  p_quantity integer,
  p_reason_code text,
  p_reason_details text default null
)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_item record;
  v_previously_requested_quantity integer := 0;
  v_result jsonb;
begin
  if p_quantity is null or p_quantity < 1 then
    raise exception 'INVALID_RETURN_QUANTITY';
  end if;
  if p_reason_code not in ('damaged','not_as_described','wrong_item','missing_item','not_received','changed_mind','other') then
    raise exception 'INVALID_RETURN_REASON';
  end if;
  if length(coalesce(p_reason_details, '')) > 1000 then
    raise exception 'RETURN_DETAILS_TOO_LONG';
  end if;

  -- Lock the order item so concurrent requests cannot both consume the same
  -- remaining returnable quantity.
  select oi.id as order_item_id, oi.order_id, oi.seller_id, oi.quantity, oi.unit_price,
         o.customer_id, o.currency, o.order_status
  into v_item
  from public.order_items oi
  join public.orders o on o.id = oi.order_id
  where oi.id = p_order_item_id and o.customer_id = p_customer_id
  for update of oi, o;

  if not found then raise exception 'ORDER_ITEM_NOT_FOUND'; end if;
  if v_item.order_status not in ('paid','processing','shipped','delivered','partially_refunded') then
    raise exception 'ORDER_NOT_ELIGIBLE_FOR_AFTER_SALES';
  end if;

  -- Rejected or cancelled requests do not consume the purchased quantity.
  -- Accepted, approved, pending, refunded and closed requests remain counted
  -- so a later request cannot exceed the original purchased quantity.
  select coalesce(sum(r.requested_quantity), 0)::integer
    into v_previously_requested_quantity
  from public.order_return_requests r
  where r.order_item_id = p_order_item_id
    and r.request_status not in ('seller_rejected','rejected','cancelled');

  if v_previously_requested_quantity + p_quantity > v_item.quantity then
    raise exception 'RETURN_QUANTITY_EXCEEDS_REMAINING_PURCHASE';
  end if;

  insert into public.order_return_requests (
    order_id, order_item_id, customer_id, seller_id, requested_quantity,
    requested_amount, currency, reason_code, reason_details, request_status
  ) values (
    v_item.order_id, v_item.order_item_id, p_customer_id, v_item.seller_id,
    p_quantity, v_item.unit_price * p_quantity, v_item.currency, p_reason_code,
    nullif(btrim(coalesce(p_reason_details, '')), ''), 'submitted'
  )
  returning to_jsonb(public.order_return_requests.*) into v_result;
  return v_result;
exception when unique_violation then
  raise exception 'ACTIVE_REQUEST_EXISTS';
end;
$$;

revoke all on function public.create_order_return_request(uuid, uuid, integer, text, text) from public, anon, authenticated;
grant execute on function public.create_order_return_request(uuid, uuid, integer, text, text) to service_role;
