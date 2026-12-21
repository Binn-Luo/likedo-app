-- Behavioral assertions for checkout_create_orders. Run after fixture + migration.
do $$
declare
  v_result jsonb;
  v_retry jsonb;
  v_order_id uuid;
  v_error text;
  v_count integer;
begin
  -- Hardened SECURITY DEFINER config and least-privilege execution.
  if not exists (
    select 1 from pg_proc
    where oid = 'public.checkout_create_orders(uuid,uuid,text)'::regprocedure
      and prosecdef
      and coalesce(array_to_string(proconfig, ','), '') = 'search_path=""'
      and not has_schema_privilege('anon', 'public', 'CREATE')
      and not has_schema_privilege('authenticated', 'public', 'CREATE')
  ) then
    raise exception 'CHECKOUT_SEARCH_PATH_NOT_EMPTY';
  end if;
  if has_function_privilege('anon','public.checkout_create_orders(uuid,uuid,text)','EXECUTE')
     or has_function_privilege('authenticated','public.checkout_create_orders(uuid,uuid,text)','EXECUTE')
     or not has_function_privilege('service_role','public.checkout_create_orders(uuid,uuid,text)','EXECUTE') then
    raise exception 'CHECKOUT_EXECUTE_ACL_INVALID';
  end if;

  -- A variant product cannot be purchased with a null variant_id.
  insert into public.products(id,seller_id,title,currency,price,stock_quantity,status)
  values ('30000000-0000-0000-0000-000000000003',
          '20000000-0000-0000-0000-000000000002','Variant item','USD',99,40,'active');
  insert into public.product_variants(id,product_id,sku,title,price,stock_quantity)
  values ('31000000-0000-0000-0000-000000000003',
          '30000000-0000-0000-0000-000000000003','VAR-001','Blue / Small',12.50,10);
  insert into public.cart_items(id,user_id,product_id,variant_id,quantity)
  values ('32000000-0000-0000-0000-000000000003',
          '10000000-0000-0000-0000-000000000001',
          '30000000-0000-0000-0000-000000000003',null,1);
  begin
    perform public.checkout_create_orders(
      '10000000-0000-0000-0000-000000000001',
      '11000000-0000-0000-0000-000000000001',
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    );
    raise exception 'EXPECTED_VARIANT_REQUIRED_NOT_RAISED';
  exception when others then
    get stacked diagnostics v_error = message_text;
    if v_error <> 'VARIANT_REQUIRED' then raise; end if;
  end;
  if (select count(*) from public.cart_items where id='32000000-0000-0000-0000-000000000003') <> 1
     or (select stock_quantity from public.product_variants where id='31000000-0000-0000-0000-000000000003') <> 10
     or exists (select 1 from public.orders where idempotency_key like '%aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa:%') then
    raise exception 'VARIANT_REQUIRED_DID_NOT_PRESERVE_STATE';
  end if;
  delete from public.cart_items where id='32000000-0000-0000-0000-000000000003';

  -- Valid SKU uses SKU price and SKU inventory, not parent product price/stock.
  insert into public.cart_items(id,user_id,product_id,variant_id,quantity)
  values ('33000000-0000-0000-0000-000000000003',
          '10000000-0000-0000-0000-000000000001',
          '30000000-0000-0000-0000-000000000003',
          '31000000-0000-0000-0000-000000000003',2);
  v_result := public.checkout_create_orders(
    '10000000-0000-0000-0000-000000000001',
    '11000000-0000-0000-0000-000000000001',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  );
  v_order_id := (v_result->0->>'id')::uuid;
  if v_order_id is null
     or (select unit_price from public.order_items where order_id=v_order_id) <> 12.50
     or (select line_total from public.order_items where order_id=v_order_id) <> 25.00
     or (select subtotal from public.orders where id=v_order_id) <> 25.00
     or (select stock_quantity from public.product_variants where id='31000000-0000-0000-0000-000000000003') <> 8
     or (select stock_quantity from public.products where id='30000000-0000-0000-0000-000000000003') <> 40
     or exists (select 1 from public.cart_items where id='33000000-0000-0000-0000-000000000003') then
    raise exception 'SKU_PRICE_OR_STOCK_ASSERTION_FAILED';
  end if;

  -- Same idempotency key returns the original order without reserving stock twice.
  v_retry := public.checkout_create_orders(
    '10000000-0000-0000-0000-000000000001',
    '11000000-0000-0000-0000-000000000001',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  );
  if v_retry->0->>'id' <> v_order_id::text
     or (select count(*) from public.orders where customer_id='10000000-0000-0000-0000-000000000001'
         and idempotency_key like '%bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb:%') <> 1
     or (select stock_quantity from public.product_variants where id='31000000-0000-0000-0000-000000000003') <> 8 then
    raise exception 'IDEMPOTENT_RETRY_CREATED_DUPLICATE_ORDER_OR_RESERVATION';
  end if;

  -- Force a failure after the first SKU has been decremented; the entire call must roll back.
  insert into public.products(id,seller_id,title,currency,price,stock_quantity,status) values
   ('40000000-0000-0000-0000-000000000004','20000000-0000-0000-0000-000000000002','First SKU','USD',50,100,'active'),
   ('50000000-0000-0000-0000-000000000005','20000000-0000-0000-0000-000000000002','Second SKU','USD',60,100,'active');
  insert into public.product_variants(id,product_id,sku,title,price,stock_quantity) values
   ('41000000-0000-0000-0000-000000000004','40000000-0000-0000-0000-000000000004','FIRST-1','First',15,5),
   ('51000000-0000-0000-0000-000000000005','50000000-0000-0000-0000-000000000005','SECOND-1','Second',20,1);
  insert into public.cart_items(id,user_id,product_id,variant_id,quantity) values
   ('42000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000004','41000000-0000-0000-0000-000000000004',2),
   ('52000000-0000-0000-0000-000000000005','10000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000005','51000000-0000-0000-0000-000000000005',2);
  begin
    perform public.checkout_create_orders(
      '10000000-0000-0000-0000-000000000001',
      '11000000-0000-0000-0000-000000000001',
      'cccccccc-cccc-4ccc-8ccc-cccccccccccc'
    );
    raise exception 'EXPECTED_INSUFFICIENT_VARIANT_STOCK_NOT_RAISED';
  exception when others then
    get stacked diagnostics v_error = message_text;
    if v_error <> 'INSUFFICIENT_VARIANT_STOCK' then raise; end if;
  end;
  if (select stock_quantity from public.product_variants where id='41000000-0000-0000-0000-000000000004') <> 5
     or (select stock_quantity from public.product_variants where id='51000000-0000-0000-0000-000000000005') <> 1
     or (select count(*) from public.cart_items where id in (
       '42000000-0000-0000-0000-000000000004','52000000-0000-0000-0000-000000000005')) <> 2
     or exists (select 1 from public.orders where idempotency_key like '%cccccccc-cccc-4ccc-8ccc-cccccccccccc:%') then
    raise exception 'CHECKOUT_FAILURE_DID_NOT_ROLL_BACK_ALL_WRITES';
  end if;
end;
$$;

select 'checkout_sku_transactional_assertions_passed' as result;


-- Expired unpaid reservations release SKU inventory exactly once.
do $$
declare
  v_order_id uuid;
  v_released integer;
begin
  update public.orders
  set reservation_expires_at = now() - interval '1 minute'
  where id = (
    select id from public.orders
    where idempotency_key like '%bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb:%'
    limit 1
  )
  returning id into v_order_id;
  if v_order_id is null then raise exception 'EXPIRY_FIXTURE_ORDER_MISSING'; end if;

  v_released := public.release_expired_checkout_reservations();
  if v_released <> 1
     or (select stock_quantity from public.product_variants where id='31000000-0000-0000-0000-000000000003') <> 10
     or (select order_status from public.orders where id=v_order_id) <> 'cancelled'
     or (select cancellation_reason from public.orders where id=v_order_id) <> 'payment_timeout'
     or (select reservation_released_at from public.orders where id=v_order_id) is null then
    raise exception 'EXPIRED_RESERVATION_RELEASE_FAILED released=% stock=% status=% reason=% released_at=% expires_at=%',
      v_released,
      (select stock_quantity from public.product_variants where id='31000000-0000-0000-0000-000000000003'),
      (select order_status from public.orders where id=v_order_id),
      (select cancellation_reason from public.orders where id=v_order_id),
      (select reservation_released_at from public.orders where id=v_order_id),
      (select reservation_expires_at from public.orders where id=v_order_id);
  end if;

  if public.release_expired_checkout_reservations() <> 0
     or (select stock_quantity from public.product_variants where id='31000000-0000-0000-0000-000000000003') <> 10 then
    raise exception 'EXPIRED_RESERVATION_RELEASED_MORE_THAN_ONCE';
  end if;
end;
$$;

select 'checkout_reservation_expiry_assertions_passed' as result;
