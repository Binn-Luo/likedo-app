-- Isolated PostgreSQL fixture matching the production checkout RPC dependencies.
create extension if not exists pgcrypto;
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;

create schema auth;
create or replace function auth.uid()
returns uuid
language sql
stable
as $auth_uid$ select null::uuid $auth_uid$;
create table auth.users(id uuid primary key);
insert into auth.users(id) values
 ('10000000-0000-0000-0000-000000000001'),
 ('20000000-0000-0000-0000-000000000002');

create table public.profiles(id uuid primary key references auth.users(id));
insert into public.profiles values
 ('10000000-0000-0000-0000-000000000001'),
 ('20000000-0000-0000-0000-000000000002');

create table public.customer_addresses(
 id uuid primary key,
 user_id uuid not null references public.profiles(id),
 recipient_name text not null,
 phone text not null,
 country_code char(2) not null,
 city text not null,
 address_line1 text not null
);
insert into public.customer_addresses values
 ('11000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','Buyer','123456789','US','Test City','1 Test Road');

create table public.products(
 id uuid primary key,
 seller_id uuid not null references public.profiles(id),
 title text not null,
 currency char(3) not null default 'USD',
 price numeric not null,
 stock_quantity integer not null default 0,
 status text not null default 'active',
 updated_at timestamptz not null default now()
);
create table public.product_variants(
 id uuid primary key,
 product_id uuid not null references public.products(id),
 sku text,
 title text not null,
 price numeric,
 stock_quantity integer not null default 0,
 is_active boolean not null default true
);
create table public.cart_items(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id),
 product_id uuid not null references public.products(id),
 variant_id uuid references public.product_variants(id),
 quantity integer not null check(quantity > 0),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.orders(
 id uuid primary key,
 customer_id uuid not null references public.profiles(id),
 order_number text not null,
 currency char(3) not null,
 subtotal numeric not null,
 tax_total numeric not null default 0,
 shipping_total numeric not null default 0,
 discount_total numeric not null default 0,
 grand_total numeric not null,
 order_status text not null,
 idempotency_key text not null,
 shipping_address_snapshot jsonb,
 reservation_expires_at timestamptz,
 reservation_released_at timestamptz,
 pricing_status text not null default 'estimate_only',
 cancellation_reason text,
 placed_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.order_items(
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 seller_id uuid not null references public.profiles(id),
 product_id uuid references public.products(id),
 variant_id uuid references public.product_variants(id),
 product_title_snapshot text not null,
 variant_title_snapshot text,
 sku_snapshot text,
 quantity integer not null,
 unit_price numeric not null,
 line_total numeric not null,
 created_at timestamptz not null default now()
);

create or replace function public.release_expired_checkout_reservations()
returns integer language sql as $$ select 0 $$;

grant usage on schema public to anon, authenticated, service_role;
