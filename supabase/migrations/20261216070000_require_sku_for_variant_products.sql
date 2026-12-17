-- Prevent checkout from bypassing SKU-level price and inventory.
-- Function body is based on the live production definition reviewed on 2026-12-16.

CREATE OR REPLACE FUNCTION public.checkout_create_orders(p_customer_id uuid, p_address_id uuid, p_idempotency_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_address jsonb;
  v_currency text;
  v_order_id uuid;
  v_order_number text;
  v_order_key text;
  v_item record;
  v_stock integer;
  v_unit_price numeric;
  v_subtotal numeric;
  v_existing jsonb;
  v_result jsonb := '[]'::jsonb;
  v_seller_id uuid;
  v_product_title text;
  v_product_price numeric;
  v_product_currency text;
  v_variant_title text;
  v_variant_sku text;
  v_variant_price numeric;
  v_expires_at timestamptz;
begin
  if p_customer_id is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;
  if p_address_id is null then
    raise exception 'ADDRESS_REQUIRED' using errcode = '22023';
  end if;
  if p_idempotency_key is null
     or trim(p_idempotency_key) !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    raise exception 'INVALID_IDEMPOTENCY_KEY' using errcode = '22023';
  end if;

  -- Serialize retries with the same customer-scoped idempotency key.
  perform pg_advisory_xact_lock(
    hashtextextended(p_customer_id::text || ':' || trim(p_idempotency_key), 0)
  );

  perform public.release_expired_checkout_reservations();

  select to_jsonb(a) - 'user_id'
    into v_address
  from public.customer_addresses a
  where a.id = p_address_id
    and a.user_id = p_customer_id;
  if v_address is null then
    raise exception 'ADDRESS_NOT_FOUND' using errcode = 'P0002';
  end if;

  -- A retry with the same key returns the original orders, never a second order or reservation.
  select jsonb_agg(jsonb_build_object(
    'id', o.id,
    'order_number', o.order_number,
    'currency', o.currency,
    'subtotal', o.subtotal,
    'grand_total', o.grand_total,
    'order_status', o.order_status,
    'reservation_expires_at', o.reservation_expires_at,
    'pricing_status', o.pricing_status
  ) order by o.currency)
  into v_existing
  from public.orders o
  where o.customer_id = p_customer_id
    and o.idempotency_key like p_customer_id::text || ':' || trim(p_idempotency_key) || ':%';

  if v_existing is not null then
    return v_existing;
  end if;

  perform 1 from public.cart_items c
  where c.user_id = p_customer_id
  for update;
  if not found then
    raise exception 'CART_EMPTY' using errcode = 'P0002';
  end if;

  if exists (
    select 1
    from public.cart_items c
    join public.products p on p.id = c.product_id
    where c.user_id = p_customer_id
      and p.status <> 'active'
  ) then
    raise exception 'PRODUCT_UNAVAILABLE' using errcode = 'P0002';
  end if;

  for v_currency in
    select distinct p.currency::text
    from public.cart_items c
    join public.products p on p.id = c.product_id
    where c.user_id = p_customer_id
    order by p.currency::text
  loop
    v_order_key := p_customer_id::text || ':' || trim(p_idempotency_key) || ':' || v_currency;
    v_order_id := gen_random_uuid();
    v_order_number := 'LD' || to_char(now() at time zone 'utc', 'YYYYMMDD')
      || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));
    v_expires_at := now() + interval '20 minutes';

    insert into public.orders (
      id, customer_id, order_number, currency, subtotal,
      tax_total, shipping_total, discount_total, grand_total,
      order_status, idempotency_key, shipping_address_snapshot,
      reservation_expires_at, pricing_status
    ) values (
      v_order_id, p_customer_id, v_order_number, v_currency,
      0, 0, 0, 0, 0,
      'pending_payment', v_order_key, v_address,
      v_expires_at, 'estimate_only'
    );

    v_subtotal := 0;

    for v_item in
      select c.id as cart_item_id, c.product_id, c.variant_id, c.quantity
      from public.cart_items c
      join public.products p on p.id = c.product_id
      where c.user_id = p_customer_id
        and p.currency::text = v_currency
      order by c.product_id, c.variant_id nulls first, c.id
      for update of c
    loop
      -- Lock the parent product before reading seller, title, price or stock.
      select p.seller_id, p.title, p.price, p.currency::text, p.stock_quantity
        into v_seller_id, v_product_title, v_product_price, v_product_currency, v_stock
      from public.products p
      where p.id = v_item.product_id
        and p.status = 'active'
      for update;
      if not found then
        raise exception 'PRODUCT_UNAVAILABLE' using errcode = 'P0002';
      end if;
      if v_product_currency is distinct from v_currency then
        raise exception 'PRODUCT_CURRENCY_CHANGED' using errcode = 'P0001';
      end if;

      v_variant_title := null;
      v_variant_sku := null;
      v_variant_price := null;

      if v_item.variant_id is null then
        -- Variant products must be purchased through an active SKU.
        if exists (
          select 1 from public.product_variants pv
          where pv.product_id = v_item.product_id
        ) then
          raise exception 'VARIANT_REQUIRED' using errcode = '22023';
        end if;
        if v_stock < v_item.quantity then
          raise exception 'INSUFFICIENT_STOCK' using errcode = 'P0001';
        end if;
        update public.products
        set stock_quantity = stock_quantity - v_item.quantity,
            updated_at = now()
        where id = v_item.product_id;
        v_unit_price := v_product_price;
      else
        -- Lock the selected SKU and read its current price / stock atomically.
        select pv.title, pv.sku, pv.price, pv.stock_quantity
          into v_variant_title, v_variant_sku, v_variant_price, v_stock
        from public.product_variants pv
        where pv.id = v_item.variant_id
          and pv.product_id = v_item.product_id
          and pv.is_active = true
        for update;
        if not found then
          raise exception 'VARIANT_UNAVAILABLE' using errcode = 'P0002';
        end if;
        if v_stock < v_item.quantity then
          raise exception 'INSUFFICIENT_VARIANT_STOCK' using errcode = 'P0001';
        end if;
        update public.product_variants
        set stock_quantity = stock_quantity - v_item.quantity
        where id = v_item.variant_id;
        v_unit_price := coalesce(v_variant_price, v_product_price);
      end if;

      insert into public.order_items (
        order_id, seller_id, product_id, variant_id,
        product_title_snapshot, variant_title_snapshot, sku_snapshot,
        quantity, unit_price, line_total
      ) values (
        v_order_id, v_seller_id, v_item.product_id, v_item.variant_id,
        v_product_title, v_variant_title, v_variant_sku,
        v_item.quantity, v_unit_price, v_unit_price * v_item.quantity
      );

      -- Keep the full numeric precision; currency-specific minor-unit rounding belongs in the quote / payment layer.
      v_subtotal := v_subtotal + (v_unit_price * v_item.quantity);
      delete from public.cart_items where id = v_item.cart_item_id;
    end loop;

    update public.orders
    set subtotal = v_subtotal,
        grand_total = v_subtotal,
        updated_at = now()
    where id = v_order_id;

    v_result := v_result || jsonb_build_array(jsonb_build_object(
      'id', v_order_id,
      'order_number', v_order_number,
      'currency', v_currency,
      'subtotal', v_subtotal,
      'grand_total', v_subtotal,
      'order_status', 'pending_payment',
      'reservation_expires_at', v_expires_at,
      'pricing_status', 'estimate_only'
    ));
  end loop;

  return v_result;
end;
$function$;

-- Preserve the existing server-only RPC privilege boundary.
revoke all on function public.checkout_create_orders(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.checkout_create_orders(uuid, uuid, text) to service_role;
