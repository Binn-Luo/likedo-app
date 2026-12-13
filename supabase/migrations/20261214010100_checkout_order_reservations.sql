-- Checkout orders, inventory reservations, shipment tracking and cart SKU policy repair.
alter table public.orders
  add column if not exists shipping_address_snapshot jsonb,
  add column if not exists reservation_expires_at timestamptz,
  add column if not exists reservation_released_at timestamptz,
  add column if not exists pricing_status text not null default 'estimate_only',
  add column if not exists cancellation_reason text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'orders_pricing_status_check'
      and conrelid = 'public.orders'::regclass
  ) then
    alter table public.orders
      add constraint orders_pricing_status_check
      check (pricing_status in ('estimate_only', 'finalized'));
  end if;
end $$;

alter table public.order_items
  add column if not exists variant_id uuid;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'order_items_variant_id_fkey'
      and conrelid = 'public.order_items'::regclass
  ) then
    alter table public.order_items
      add constraint order_items_variant_id_fkey
      foreign key (variant_id) references public.product_variants(id) on delete restrict;
  end if;
end $$;

create table if not exists public.order_shipments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  seller_id uuid not null references public.profiles(id) on delete restrict,
  carrier text,
  tracking_number text,
  shipment_status text not null default 'preparing'
    check (shipment_status in ('preparing', 'shipped', 'delivered', 'exception')),
  shipped_at timestamptz,
  delivered_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(order_id, seller_id)
);

create index if not exists order_shipments_seller_created_idx
  on public.order_shipments(seller_id, created_at desc);
create index if not exists order_shipments_order_idx
  on public.order_shipments(order_id);

alter table public.order_shipments enable row level security;
drop policy if exists "customers and sellers read their shipments" on public.order_shipments;
create policy "customers and sellers read their shipments"
  on public.order_shipments for select to authenticated
  using (
    seller_id = (select auth.uid())
    or exists (
      select 1 from public.orders o
      where o.id = order_shipments.order_id
        and o.customer_id = (select auth.uid())
    )
  );

revoke all on public.order_shipments from anon, authenticated;
grant select on public.order_shipments to authenticated;

-- Fix the variant-to-product comparison in both cart write policies.
drop policy if exists "users add own purchasable cart items" on public.cart_items;
create policy "users add own purchasable cart items"
  on public.cart_items for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.products p
      where p.id = cart_items.product_id
        and p.status = 'active'
        and (
          (cart_items.variant_id is null and cart_items.quantity <= p.stock_quantity)
          or (
            cart_items.variant_id is not null
            and exists (
              select 1 from public.product_variants v
              where v.id = cart_items.variant_id
                and v.product_id = cart_items.product_id
                and v.is_active = true
                and cart_items.quantity <= v.stock_quantity
            )
          )
        )
    )
  );

drop policy if exists "users update own cart" on public.cart_items;
create policy "users update own cart"
  on public.cart_items for update to authenticated
  using (user_id = (select auth.uid()))
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.products p
      where p.id = cart_items.product_id
        and p.status = 'active'
        and (
          (cart_items.variant_id is null and cart_items.quantity <= p.stock_quantity)
          or (
            cart_items.variant_id is not null
            and exists (
              select 1 from public.product_variants v
              where v.id = cart_items.variant_id
                and v.product_id = cart_items.product_id
                and v.is_active = true
                and cart_items.quantity <= v.stock_quantity
            )
          )
        )
    )
  );

create or replace function public.release_expired_checkout_reservations()
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_order record;
  v_line record;
  v_released integer := 0;
begin
  for v_order in
    select id
    from public.orders
    where order_status = 'pending_payment'
      and reservation_expires_at is not null
      and reservation_expires_at <= now()
      and reservation_released_at is null
    order by reservation_expires_at
    for update skip locked
  loop
    for v_line in
      select product_id, variant_id, quantity
      from public.order_items
      where order_id = v_order.id
      order by product_id, variant_id nulls first
    loop
      if v_line.variant_id is not null then
        update public.product_variants
        set stock_quantity = stock_quantity + v_line.quantity
        where id = v_line.variant_id;
      elsif v_line.product_id is not null then
        update public.products
        set stock_quantity = stock_quantity + v_line.quantity,
            updated_at = now()
        where id = v_line.product_id;
      end if;
    end loop;

    update public.orders
    set order_status = 'cancelled',
        cancellation_reason = 'payment_timeout',
        reservation_released_at = now(),
        updated_at = now()
    where id = v_order.id
      and reservation_released_at is null;
    v_released := v_released + 1;
  end loop;
  return v_released;
end;
$$;

create or replace function public.checkout_create_orders(
  p_customer_id uuid,
  p_address_id uuid,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_address jsonb;
  v_currency text;
  v_order_id uuid;
  v_order_number text;
  v_order_key text;
  v_item record;
  v_stock integer;
  v_unit_price numeric(12,2);
  v_subtotal numeric(12,2);
  v_existing jsonb;
  v_result jsonb := '[]'::jsonb;
begin
  if p_customer_id is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;
  if p_address_id is null then
    raise exception 'ADDRESS_REQUIRED' using errcode = '22023';
  end if;
  if p_idempotency_key is null
     or trim(p_idempotency_key) !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}

  perform public.release_expired_checkout_reservations();

  select to_jsonb(a) - 'user_id'
    into v_address
  from public.customer_addresses a
  where a.id = p_address_id
    and a.user_id = p_customer_id;
  if v_address is null then
    raise exception 'ADDRESS_NOT_FOUND' using errcode = 'P0002';
  end if;

  -- A retry with the same key returns the original orders, never a second charge/order.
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

    insert into public.orders (
      id, customer_id, order_number, currency, subtotal,
      tax_total, shipping_total, discount_total, grand_total,
      order_status, idempotency_key, shipping_address_snapshot,
      reservation_expires_at, pricing_status
    ) values (
      v_order_id, p_customer_id, v_order_number, v_currency,
      0, 0, 0, 0, 0,
      'pending_payment', v_order_key, v_address,
      now() + interval '20 minutes', 'estimate_only'
    );

    v_subtotal := 0;

    for v_item in
      select
        c.id as cart_item_id,
        c.product_id,
        c.variant_id,
        c.quantity,
        p.seller_id,
        p.title as product_title,
        p.price as product_price,
        p.currency::text as currency,
        v.title as variant_title,
        v.sku as variant_sku,
        v.price as variant_price,
        v.is_active as variant_active,
        v.product_id as variant_product_id
      from public.cart_items c
      join public.products p on p.id = c.product_id
      left join public.product_variants v on v.id = c.variant_id
      where c.user_id = p_customer_id
        and p.currency::text = v_currency
      order by c.product_id, c.variant_id nulls first, c.id
      for update of c
    loop
      if v_item.variant_id is not null
         and (v_item.variant_product_id is distinct from v_item.product_id
              or v_item.variant_active is distinct from true) then
        raise exception 'VARIANT_UNAVAILABLE' using errcode = 'P0002';
      end if;

      if v_item.variant_id is null then
        select p.stock_quantity into v_stock
        from public.products p
        where p.id = v_item.product_id and p.status = 'active'
        for update;
        if not found or v_stock < v_item.quantity then
          raise exception 'INSUFFICIENT_STOCK' using errcode = 'P0001';
        end if;
        update public.products
        set stock_quantity = stock_quantity - v_item.quantity,
            updated_at = now()
        where id = v_item.product_id;
        v_unit_price := v_item.product_price;
      else
        select pv.stock_quantity into v_stock
        from public.product_variants pv
        where pv.id = v_item.variant_id
          and pv.product_id = v_item.product_id
          and pv.is_active = true
        for update;
        if not found or v_stock < v_item.quantity then
          raise exception 'INSUFFICIENT_VARIANT_STOCK' using errcode = 'P0001';
        end if;
        update public.product_variants
        set stock_quantity = stock_quantity - v_item.quantity
        where id = v_item.variant_id;
        v_unit_price := coalesce(v_item.variant_price, v_item.product_price);
      end if;

      insert into public.order_items (
        order_id, seller_id, product_id, variant_id,
        product_title_snapshot, variant_title_snapshot, sku_snapshot,
        quantity, unit_price, line_total
      ) values (
        v_order_id, v_item.seller_id, v_item.product_id, v_item.variant_id,
        v_item.product_title, v_item.variant_title, v_item.variant_sku,
        v_item.quantity, v_unit_price, round(v_unit_price * v_item.quantity, 2)
      );

      v_subtotal := v_subtotal + round(v_unit_price * v_item.quantity, 2);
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
      'reservation_expires_at', now() + interval '20 minutes',
      'pricing_status', 'estimate_only'
    ));
  end loop;

  return v_result;
end;
$$;

create or replace function public.customer_cancel_checkout_order(
  p_customer_id uuid,
  p_order_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_order public.orders%rowtype;
  v_line record;
begin
  select * into v_order
  from public.orders
  where id = p_order_id and customer_id = p_customer_id
  for update;

  if not found then
    raise exception 'ORDER_NOT_FOUND' using errcode = 'P0002';
  end if;
  if v_order.order_status <> 'pending_payment'
     or v_order.reservation_released_at is not null then
    return false;
  end if;

  for v_line in
    select product_id, variant_id, quantity
    from public.order_items
    where order_id = p_order_id
    order by product_id, variant_id nulls first
  loop
    if v_line.variant_id is not null then
      update public.product_variants
      set stock_quantity = stock_quantity + v_line.quantity
      where id = v_line.variant_id;
    elsif v_line.product_id is not null then
      update public.products
      set stock_quantity = stock_quantity + v_line.quantity,
          updated_at = now()
      where id = v_line.product_id;
    end if;
  end loop;

  update public.orders
  set order_status = 'cancelled',
      cancellation_reason = 'customer_cancelled',
      reservation_released_at = now(),
      updated_at = now()
  where id = p_order_id;

  return true;
end;
$$;

revoke all on function public.checkout_create_orders(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.checkout_create_orders(uuid, uuid, text) to service_role;
revoke all on function public.customer_cancel_checkout_order(uuid, uuid) from public, anon, authenticated;
grant execute on function public.customer_cancel_checkout_order(uuid, uuid) to service_role;
revoke all on function public.release_expired_checkout_reservations() from public, anon, authenticated;
grant execute on function public.release_expired_checkout_reservations() to service_role;

comment on column public.orders.shipping_address_snapshot is
  'Immutable delivery address snapshot captured at checkout; visible only through customer/seller-scoped server workflows.';
comment on column public.orders.pricing_status is
  'estimate_only until jurisdiction-specific tax, shipping and discount calculations are finalized.';
comment on column public.orders.reservation_expires_at is
  'Inventory hold expiry for unpaid checkout orders.';


create index if not exists cart_items_product_fk_idx on public.cart_items(product_id);
create index if not exists cart_items_variant_fk_idx on public.cart_items(variant_id);
create index if not exists order_items_product_fk_idx on public.order_items(product_id);
create index if not exists order_items_variant_fk_idx on public.order_items(variant_id);

-- Expire abandoned unpaid inventory reservations automatically.
create extension if not exists pg_cron with schema pg_catalog;
do $$
begin
  if not exists (
    select 1 from cron.job
    where jobname = 'likedo-release-expired-checkouts'
  ) then
    perform cron.schedule(
      'likedo-release-expired-checkouts',
      '* * * * *',
      'select public.release_expired_checkout_reservations();'
    );
  end if;
end $$;
 then
    raise exception 'INVALID_IDEMPOTENCY_KEY' using errcode = '22023';
  end if;

  perform public.release_expired_checkout_reservations();

  select to_jsonb(a) - 'user_id'
    into v_address
  from public.customer_addresses a
  where a.id = p_address_id
    and a.user_id = p_customer_id;
  if v_address is null then
    raise exception 'ADDRESS_NOT_FOUND' using errcode = 'P0002';
  end if;

  -- A retry with the same key returns the original orders, never a second charge/order.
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

    insert into public.orders (
      id, customer_id, order_number, currency, subtotal,
      tax_total, shipping_total, discount_total, grand_total,
      order_status, idempotency_key, shipping_address_snapshot,
      reservation_expires_at, pricing_status
    ) values (
      v_order_id, p_customer_id, v_order_number, v_currency,
      0, 0, 0, 0, 0,
      'pending_payment', v_order_key, v_address,
      now() + interval '20 minutes', 'estimate_only'
    );

    v_subtotal := 0;

    for v_item in
      select
        c.id as cart_item_id,
        c.product_id,
        c.variant_id,
        c.quantity,
        p.seller_id,
        p.title as product_title,
        p.price as product_price,
        p.currency::text as currency,
        v.title as variant_title,
        v.sku as variant_sku,
        v.price as variant_price,
        v.is_active as variant_active,
        v.product_id as variant_product_id
      from public.cart_items c
      join public.products p on p.id = c.product_id
      left join public.product_variants v on v.id = c.variant_id
      where c.user_id = p_customer_id
        and p.currency::text = v_currency
      order by c.product_id, c.variant_id nulls first, c.id
      for update of c
    loop
      if v_item.variant_id is not null
         and (v_item.variant_product_id is distinct from v_item.product_id
              or v_item.variant_active is distinct from true) then
        raise exception 'VARIANT_UNAVAILABLE' using errcode = 'P0002';
      end if;

      if v_item.variant_id is null then
        select p.stock_quantity into v_stock
        from public.products p
        where p.id = v_item.product_id and p.status = 'active'
        for update;
        if not found or v_stock < v_item.quantity then
          raise exception 'INSUFFICIENT_STOCK' using errcode = 'P0001';
        end if;
        update public.products
        set stock_quantity = stock_quantity - v_item.quantity,
            updated_at = now()
        where id = v_item.product_id;
        v_unit_price := v_item.product_price;
      else
        select pv.stock_quantity into v_stock
        from public.product_variants pv
        where pv.id = v_item.variant_id
          and pv.product_id = v_item.product_id
          and pv.is_active = true
        for update;
        if not found or v_stock < v_item.quantity then
          raise exception 'INSUFFICIENT_VARIANT_STOCK' using errcode = 'P0001';
        end if;
        update public.product_variants
        set stock_quantity = stock_quantity - v_item.quantity
        where id = v_item.variant_id;
        v_unit_price := coalesce(v_item.variant_price, v_item.product_price);
      end if;

      insert into public.order_items (
        order_id, seller_id, product_id, variant_id,
        product_title_snapshot, variant_title_snapshot, sku_snapshot,
        quantity, unit_price, line_total
      ) values (
        v_order_id, v_item.seller_id, v_item.product_id, v_item.variant_id,
        v_item.product_title, v_item.variant_title, v_item.variant_sku,
        v_item.quantity, v_unit_price, round(v_unit_price * v_item.quantity, 2)
      );

      v_subtotal := v_subtotal + round(v_unit_price * v_item.quantity, 2);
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
      'reservation_expires_at', now() + interval '20 minutes',
      'pricing_status', 'estimate_only'
    ));
  end loop;

  return v_result;
end;
$$;

create or replace function public.customer_cancel_checkout_order(
  p_customer_id uuid,
  p_order_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_order public.orders%rowtype;
  v_line record;
begin
  select * into v_order
  from public.orders
  where id = p_order_id and customer_id = p_customer_id
  for update;

  if not found then
    raise exception 'ORDER_NOT_FOUND' using errcode = 'P0002';
  end if;
  if v_order.order_status <> 'pending_payment'
     or v_order.reservation_released_at is not null then
    return false;
  end if;

  for v_line in
    select product_id, variant_id, quantity
    from public.order_items
    where order_id = p_order_id
    order by product_id, variant_id nulls first
  loop
    if v_line.variant_id is not null then
      update public.product_variants
      set stock_quantity = stock_quantity + v_line.quantity
      where id = v_line.variant_id;
    elsif v_line.product_id is not null then
      update public.products
      set stock_quantity = stock_quantity + v_line.quantity,
          updated_at = now()
      where id = v_line.product_id;
    end if;
  end loop;

  update public.orders
  set order_status = 'cancelled',
      cancellation_reason = 'customer_cancelled',
      reservation_released_at = now(),
      updated_at = now()
  where id = p_order_id;

  return true;
end;
$$;

revoke all on function public.checkout_create_orders(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.checkout_create_orders(uuid, uuid, text) to service_role;
revoke all on function public.customer_cancel_checkout_order(uuid, uuid) from public, anon, authenticated;
grant execute on function public.customer_cancel_checkout_order(uuid, uuid) to service_role;
revoke all on function public.release_expired_checkout_reservations() from public, anon, authenticated;
grant execute on function public.release_expired_checkout_reservations() to service_role;

comment on column public.orders.shipping_address_snapshot is
  'Immutable delivery address snapshot captured at checkout; visible only through customer/seller-scoped server workflows.';
comment on column public.orders.pricing_status is
  'estimate_only until jurisdiction-specific tax, shipping and discount calculations are finalized.';
comment on column public.orders.reservation_expires_at is
  'Inventory hold expiry for unpaid checkout orders.';


create index if not exists cart_items_product_fk_idx on public.cart_items(product_id);
create index if not exists cart_items_variant_fk_idx on public.cart_items(variant_id);
create index if not exists order_items_product_fk_idx on public.order_items(product_id);
create index if not exists order_items_variant_fk_idx on public.order_items(variant_id);

-- Expire abandoned unpaid inventory reservations automatically.
create extension if not exists pg_cron with schema pg_catalog;
do $$
begin
  if not exists (
    select 1 from cron.job
    where jobname = 'likedo-release-expired-checkouts'
  ) then
    perform cron.schedule(
      'likedo-release-expired-checkouts',
      '* * * * *',
      'select public.release_expired_checkout_reservations();'
    );
  end if;
end $$;
