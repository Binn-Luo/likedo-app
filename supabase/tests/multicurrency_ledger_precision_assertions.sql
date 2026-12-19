-- Assert the migrated ledger preserves exact four-decimal values for every monetary column.
do $$
declare
  v_table text;
  v_column text;
  v_scale integer;
begin
  for v_table, v_column in
    select * from (values
      ('orders','subtotal'),('orders','tax_total'),('orders','shipping_total'),
      ('orders','discount_total'),('orders','grand_total'),
      ('order_items','unit_price'),('order_items','line_total'),
      ('payment_transactions','amount'),('refund_records','amount')
    ) as required(table_name,column_name)
  loop
    select numeric_scale into v_scale
    from information_schema.columns
    where table_schema='public'
      and table_name=v_table
      and column_name=v_column
      and data_type='numeric';
    if v_scale is distinct from 4 then
      raise exception 'MONEY_COLUMN_SCALE_INVALID: %.% expected 4 got %',v_table,v_column,v_scale;
    end if;
  end loop;
end
$$;

insert into public.orders(id,subtotal,tax_total,shipping_total,discount_total,grand_total)
values ('30000000-0000-0000-0000-000000000001',10.1234,0.0012,0.0006,0.0002,10.1250);
insert into public.order_items(id,unit_price,line_total)
values ('30000000-0000-0000-0000-000000000002',10.1234,10.1234);
insert into public.payment_transactions(id,amount)
values ('30000000-0000-0000-0000-000000000003',10.1234);
insert into public.refund_records(id,amount)
values ('30000000-0000-0000-0000-000000000004',0.0012);

do $$
begin
  if (select grand_total from public.orders where id='30000000-0000-0000-0000-000000000001') <> 10.1250
     or (select shipping_total from public.orders where id='30000000-0000-0000-0000-000000000001') <> 0.0006
     or (select unit_price from public.order_items where id='30000000-0000-0000-0000-000000000002') <> 10.1234
     or (select amount from public.payment_transactions where id='30000000-0000-0000-0000-000000000003') <> 10.1234
     or (select amount from public.refund_records where id='30000000-0000-0000-0000-000000000004') <> 0.0012 then
    raise exception 'MULTICURRENCY_LEDGER_VALUE_ROUNDTRIP_FAILED';
  end if;
end
$$;
