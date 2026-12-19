-- Minimal production-shaped PostgreSQL fixture for the order-pricing engine.
-- This database is disposable and isolated from every Supabase environment.
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    create role service_role nologin bypassrls;
  end if;
end
$$;

create schema auth;
create table auth.users (
  id uuid primary key
);

create table public.profiles (
  id uuid primary key
);

create table public.products (
  id uuid primary key,
  seller_id uuid not null references public.profiles(id),
  title text not null,
  price numeric not null check (price >= 0),
  currency character(3) not null,
  stock_quantity integer not null default 0,
  status text not null default 'active'
);

create table public.orders (
  id uuid primary key,
  customer_id uuid not null references auth.users(id),
  currency character(3) not null,
  subtotal numeric not null default 0,
  tax_total numeric not null default 0,
  shipping_total numeric not null default 0,
  discount_total numeric not null default 0,
  grand_total numeric not null default 0,
  order_status text not null,
  shipping_address_snapshot jsonb not null,
  reservation_expires_at timestamptz,
  reservation_released_at timestamptz,
  pricing_status text not null default 'estimate_only',
  updated_at timestamptz not null default now()
);

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  seller_id uuid not null references public.profiles(id),
  product_id uuid references public.products(id),
  quantity integer not null check (quantity > 0),
  line_total numeric not null check (line_total >= 0)
);

grant usage on schema public to anon, authenticated, service_role;
grant usage on schema auth to anon, authenticated, service_role;
grant select on auth.users to service_role;
grant select, insert, update, delete on public.profiles, public.products,
  public.orders, public.order_items to service_role;

insert into auth.users(id) values
  ('10000000-0000-0000-0000-000000000001'),
  ('10000000-0000-0000-0000-000000000004');

insert into public.profiles(id) values
  ('10000000-0000-0000-0000-000000000002'),
  ('10000000-0000-0000-0000-000000000003');

insert into public.products(id,seller_id,title,price,currency,stock_quantity,status) values
  ('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000002','Standard product',50,'USD',20,'active'),
  ('20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000003','Reduced product',50,'USD',20,'active'),
  ('20000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000002','Unclassified product',25,'USD',20,'active');
