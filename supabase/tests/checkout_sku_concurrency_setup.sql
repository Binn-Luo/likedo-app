-- Prepare one SKU cart row and deliberately hold the first checkout inside the
-- reservation-release dependency so a second session overlaps the same idempotency key.
delete from public.order_items;
delete from public.orders;
delete from public.cart_items;
delete from public.product_variants;
delete from public.products;

insert into public.products(id,seller_id,title,currency,price,stock_quantity,status)
values ('60000000-0000-0000-0000-000000000006',
        '20000000-0000-0000-0000-000000000002','Concurrent item','USD',40,50,'active');
insert into public.product_variants(id,product_id,sku,title,price,stock_quantity)
values ('61000000-0000-0000-0000-000000000006',
        '60000000-0000-0000-0000-000000000006','CONCURRENT-1','Standard',18,5);
insert into public.cart_items(id,user_id,product_id,variant_id,quantity)
values ('62000000-0000-0000-0000-000000000006',
        '10000000-0000-0000-0000-000000000001',
        '60000000-0000-0000-0000-000000000006',
        '61000000-0000-0000-0000-000000000006',2);

create or replace function public.release_expired_checkout_reservations()
returns integer
language plpgsql
as $$
begin
  perform pg_sleep(3);
  return 0;
end;
$$;
