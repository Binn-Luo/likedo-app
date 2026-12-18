-- Minimal isolated fixture for the seller fulfillment RPC.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;
create schema auth;
create table auth.users(id uuid primary key);
insert into auth.users values
 ('10000000-0000-0000-0000-000000000001'),
 ('20000000-0000-0000-0000-000000000002'),
 ('30000000-0000-0000-0000-000000000003');

create table public.profiles(id uuid primary key references auth.users(id));
insert into public.profiles values
 ('10000000-0000-0000-0000-000000000001'),
 ('20000000-0000-0000-0000-000000000002'),
 ('30000000-0000-0000-0000-000000000003');

create table public.orders(
 id uuid primary key,
 customer_id uuid not null references public.profiles(id),
 order_number text not null,
 order_status text not null,
 updated_at timestamptz not null default now()
);
create table public.order_items(
 id uuid primary key,
 order_id uuid not null references public.orders(id),
 seller_id uuid not null references public.profiles(id)
);
create table public.order_shipments(
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 seller_id uuid not null references public.profiles(id),
 carrier text,
 tracking_number text,
 shipment_status text not null default 'preparing',
 shipped_at timestamptz,
 delivered_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(order_id,seller_id)
);

insert into public.orders(id,customer_id,order_number,order_status) values
 ('40000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000001','LD-PAID-MULTI','paid'),
 ('50000000-0000-0000-0000-000000000005','10000000-0000-0000-0000-000000000001','LD-UNPAID','pending_payment'),
 ('60000000-0000-0000-0000-000000000006','10000000-0000-0000-0000-000000000001','LD-PROCESSING','paid');

insert into public.order_items(id,order_id,seller_id) values
 ('41000000-0000-0000-0000-000000000004','40000000-0000-0000-0000-000000000004','20000000-0000-0000-0000-000000000002'),
 ('42000000-0000-0000-0000-000000000004','40000000-0000-0000-0000-000000000004','30000000-0000-0000-0000-000000000003'),
 ('51000000-0000-0000-0000-000000000005','50000000-0000-0000-0000-000000000005','20000000-0000-0000-0000-000000000002'),
 ('61000000-0000-0000-0000-000000000006','60000000-0000-0000-0000-000000000006','20000000-0000-0000-0000-000000000002');

grant usage on schema public to anon, authenticated, service_role;
