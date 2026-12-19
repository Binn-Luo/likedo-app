-- Verify order-pricing migration, fail-closed behavior, rounding, quote reuse and ACL.
do $$
declare
  v_fn oid := 'public.finalize_order_pricing(uuid,uuid)'::regprocedure;
  v_snapshot text;
begin
  if not (select prosecdef from pg_proc where oid = v_fn) then
    raise exception 'PRICING_RPC_NOT_SECURITY_DEFINER';
  end if;
  if not (select proconfig @> array['search_path=""'] from pg_proc where oid = v_fn) then
    raise exception 'PRICING_RPC_SEARCH_PATH_NOT_EMPTY';
  end if;
  if has_function_privilege('anon', v_fn, 'EXECUTE')
     or has_function_privilege('authenticated', v_fn, 'EXECUTE')
     or not has_function_privilege('service_role', v_fn, 'EXECUTE') then
    raise exception 'PRICING_RPC_ACL_INVALID';
  end if;

  if not (select relrowsecurity from pg_class where oid = 'public.commerce_tax_rules'::regclass)
     or not (select relrowsecurity from pg_class where oid = 'public.commerce_shipping_rates'::regclass)
     or not (select relrowsecurity from pg_class where oid = 'public.order_pricing_quotes'::regclass) then
    raise exception 'PRICING_TABLE_RLS_DISABLED';
  end if;
  if has_table_privilege('anon','public.commerce_tax_rules','SELECT')
     or has_table_privilege('authenticated','public.commerce_tax_rules','SELECT')
     or not has_table_privilege('service_role','public.commerce_tax_rules','SELECT') then
    raise exception 'PRICING_CONFIGURATION_TABLE_ACL_INVALID';
  end if;

  select pg_get_functiondef(v_fn) into v_snapshot;
  if position('for update' in lower(v_snapshot)) = 0 then
    raise exception 'PRICING_ORDER_ROW_NOT_LOCKED';
  end if;
end
$$;

-- Trusted operations configuration. No tax or shipping defaults are invented by the migration.
insert into public.commerce_currency_metadata(currency,minor_unit)
values ('USD',2);

insert into public.commerce_product_tax_categories(product_id,tax_category) values
  ('20000000-0000-0000-0000-000000000001','standard'),
  ('20000000-0000-0000-0000-000000000002','reduced');

insert into public.commerce_shipping_rates(
  seller_id,country_code,currency,base_fee,per_item_fee,effective_from
) values
  ('10000000-0000-0000-0000-000000000002','SG','USD',5,1,now()-interval '1 day'),
  ('10000000-0000-0000-0000-000000000003','SG','USD',3,2,now()-interval '1 day');

insert into public.commerce_tax_rules(
  country_code,tax_category,tax_rate,tax_shipping,effective_from
) values
  ('SG','standard',0.10,true,now()-interval '1 day'),
  ('SG','reduced',0.05,false,now()-interval '1 day');

-- One multi-seller order: subtotal 150, shipping 12, tax 13.30, total 175.30.
insert into public.orders(
  id,customer_id,currency,discount_total,order_status,shipping_address_snapshot,
  reservation_expires_at,pricing_status
) values (
  '30000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001',
  'USD',0,'pending_payment',
  '{"country_code":"SG","state_region":"SG","postal_code":"018956"}',
  now()+interval '20 minutes','estimate_only'
);

insert into public.order_items(order_id,seller_id,product_id,quantity,line_total) values
  ('30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001',2,100),
  ('30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000003','20000000-0000-0000-0000-000000000002',1,50);

-- Exercise the function under the only application role granted EXECUTE.
set role service_role;
select public.finalize_order_pricing(
  '10000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000001'
);
reset role;

do $$
declare
  v_retry jsonb;
  v_count integer;
  v_quote_id uuid;
begin
  if (select array_agg(tax_category_snapshot order by tax_category_snapshot)
      from public.order_items
      where order_id='30000000-0000-0000-0000-000000000001')
      is distinct from array['reduced','standard']::text[] then
    raise exception 'ORDER_ITEM_TAX_CATEGORY_SNAPSHOT_INVALID';
  end if;

  if (select subtotal from public.order_pricing_quotes
      where order_id='30000000-0000-0000-0000-000000000001') <> 150
     or (select shipping_total from public.order_pricing_quotes
         where order_id='30000000-0000-0000-0000-000000000001') <> 12
     or (select tax_total from public.order_pricing_quotes
         where order_id='30000000-0000-0000-0000-000000000001') <> 13.30
     or (select discount_total from public.order_pricing_quotes
         where order_id='30000000-0000-0000-0000-000000000001') <> 0
     or (select grand_total from public.order_pricing_quotes
         where order_id='30000000-0000-0000-0000-000000000001') <> 175.30 then
    raise exception 'PRICING_TOTALS_INVALID';
  end if;

  if (select pricing_status from public.orders
      where id='30000000-0000-0000-0000-000000000001') <> 'finalized' then
    raise exception 'ORDER_PRICING_STATUS_NOT_FINALIZED';
  end if;

  select id into v_quote_id from public.order_pricing_quotes
  where order_id='30000000-0000-0000-0000-000000000001';

  v_retry := public.finalize_order_pricing(
    '10000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001'
  );
  if v_retry->>'reused' <> 'true'
     or v_retry->>'quote_id' <> v_quote_id::text then
    raise exception 'FINALIZED_QUOTE_NOT_REUSED';
  end if;

  select count(*) into v_count from public.order_pricing_quotes
  where order_id='30000000-0000-0000-0000-000000000001';
  if v_count <> 1 then
    raise exception 'DUPLICATE_PRICING_QUOTES_CREATED';
  end if;
end
$$;

create or replace function pg_temp.expect_pricing_error(
  p_customer_id uuid,
  p_order_id uuid,
  p_expected text
) returns void language plpgsql as $$
begin
  perform public.finalize_order_pricing(p_customer_id,p_order_id);
  raise exception 'EXPECTED_ERROR_NOT_RAISED';
exception when others then
  if sqlerrm = 'EXPECTED_ERROR_NOT_RAISED' then raise; end if;
  if position(p_expected in sqlerrm) = 0 then
    raise exception 'EXPECTED_%_GOT_%',p_expected,sqlerrm;
  end if;
end
$$;

-- Missing destination shipping rule must fail closed.
insert into public.orders(
  id,customer_id,currency,order_status,shipping_address_snapshot,
  reservation_expires_at,pricing_status
) values (
  '30000000-0000-0000-0000-000000000002',
  '10000000-0000-0000-0000-000000000001',
  'USD','pending_payment','{"country_code":"US"}',
  now()+interval '20 minutes','estimate_only'
);
insert into public.order_items(order_id,seller_id,product_id,quantity,line_total) values
  ('30000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001',1,50);
select pg_temp.expect_pricing_error(
  '10000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000002',
  'SHIPPING_RATE_NOT_CONFIGURED'
);

-- A product without a configured category snapshots as unclassified; missing tax rules block pricing.
insert into public.orders(
  id,customer_id,currency,order_status,shipping_address_snapshot,
  reservation_expires_at,pricing_status
) values (
  '30000000-0000-0000-0000-000000000003',
  '10000000-0000-0000-0000-000000000001',
  'USD','pending_payment','{"country_code":"SG"}',
  now()+interval '20 minutes','estimate_only'
);
insert into public.order_items(order_id,seller_id,product_id,quantity,line_total) values
  ('30000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000003',1,25);
select pg_temp.expect_pricing_error(
  '10000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000003',
  'TAX_RULE_NOT_CONFIGURED'
);

-- Missing currency precision blocks pricing before any totals can be finalized.
insert into public.orders(
  id,customer_id,currency,order_status,shipping_address_snapshot,
  reservation_expires_at,pricing_status
) values (
  '30000000-0000-0000-0000-000000000004',
  '10000000-0000-0000-0000-000000000001',
  'EUR','pending_payment','{"country_code":"SG"}',
  now()+interval '20 minutes','estimate_only'
);
insert into public.order_items(order_id,seller_id,product_id,quantity,line_total) values
  ('30000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001',1,50);
select pg_temp.expect_pricing_error(
  '10000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000004',
  'CURRENCY_METADATA_NOT_CONFIGURED'
);

-- Expired holds and non-payable orders cannot be quoted.
insert into public.orders(
  id,customer_id,currency,order_status,shipping_address_snapshot,
  reservation_expires_at,pricing_status
) values
  ('30000000-0000-0000-0000-000000000005','10000000-0000-0000-0000-000000000001','USD','pending_payment','{"country_code":"SG"}',now()-interval '1 minute','estimate_only'),
  ('30000000-0000-0000-0000-000000000006','10000000-0000-0000-0000-000000000001','USD','cancelled','{"country_code":"SG"}',now()+interval '20 minutes','estimate_only');
select pg_temp.expect_pricing_error(
  '10000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000005',
  'ORDER_RESERVATION_EXPIRED'
);
select pg_temp.expect_pricing_error(
  '10000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000006',
  'ORDER_NOT_PAYABLE'
);
select pg_temp.expect_pricing_error(
  '10000000-0000-0000-0000-000000000004',
  '30000000-0000-0000-0000-000000000001',
  'ORDER_NOT_FOUND'
);

-- Discounts cannot produce a zero or negative payable total.
insert into public.orders(
  id,customer_id,currency,discount_total,order_status,shipping_address_snapshot,
  reservation_expires_at,pricing_status
) values (
  '30000000-0000-0000-0000-000000000007',
  '10000000-0000-0000-0000-000000000001',
  'USD',999,'pending_payment','{"country_code":"SG"}',
  now()+interval '20 minutes','estimate_only'
);
insert into public.order_items(order_id,seller_id,product_id,quantity,line_total) values
  ('30000000-0000-0000-0000-000000000007','10000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001',1,50);
select pg_temp.expect_pricing_error(
  '10000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000007',
  'INVALID_FINAL_ORDER_TOTAL'
);


-- Zero-decimal JPY and three-decimal KWD must use their configured minor units.
insert into public.commerce_currency_metadata(currency,minor_unit)
values ('JPY',0),('KWD',3);

insert into public.commerce_shipping_rates(
  seller_id,country_code,currency,base_fee,per_item_fee,effective_from
) values
  ('10000000-0000-0000-0000-000000000002','SG','JPY',1.4,0.4,now()-interval '1 day'),
  ('10000000-0000-0000-0000-000000000002','SG','KWD',0.0014,0.0006,now()-interval '1 day');

insert into public.orders(
  id,customer_id,currency,order_status,shipping_address_snapshot,
  reservation_expires_at,pricing_status
) values
  ('30000000-0000-0000-0000-000000000008',
   '10000000-0000-0000-0000-000000000001',
   'JPY','pending_payment','{"country_code":"SG"}',
   now()+interval '20 minutes','estimate_only'),
  ('30000000-0000-0000-0000-000000000009',
   '10000000-0000-0000-0000-000000000001',
   'KWD','pending_payment','{"country_code":"SG"}',
   now()+interval '20 minutes','estimate_only');

insert into public.order_items(order_id,seller_id,product_id,quantity,line_total) values
  ('30000000-0000-0000-0000-000000000008',
   '10000000-0000-0000-0000-000000000002',
   '20000000-0000-0000-0000-000000000001',1,100.49),
  ('30000000-0000-0000-0000-000000000009',
   '10000000-0000-0000-0000-000000000002',
   '20000000-0000-0000-0000-000000000001',1,10.1234);

select public.finalize_order_pricing(
  '10000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000008'
);
select public.finalize_order_pricing(
  '10000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000009'
);

do $$
begin
  if (select shipping_total from public.order_pricing_quotes
      where order_id='30000000-0000-0000-0000-000000000008') <> 2
     or (select tax_total from public.order_pricing_quotes
         where order_id='30000000-0000-0000-0000-000000000008') <> 10
     or (select grand_total from public.order_pricing_quotes
         where order_id='30000000-0000-0000-0000-000000000008') <> 112 then
    raise exception 'JPY_MINOR_UNIT_ROUNDING_INVALID';
  end if;

  if (select shipping_total from public.order_pricing_quotes
      where order_id='30000000-0000-0000-0000-000000000009') <> 0.002
     or (select tax_total from public.order_pricing_quotes
         where order_id='30000000-0000-0000-0000-000000000009') <> 1.012
     or (select grand_total from public.order_pricing_quotes
         where order_id='30000000-0000-0000-0000-000000000009') <> 11.137 then
    raise exception 'KWD_MINOR_UNIT_ROUNDING_INVALID';
  end if;
end
$$;
