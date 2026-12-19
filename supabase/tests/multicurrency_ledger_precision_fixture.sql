-- Minimal isolated PostgreSQL fixture for the commerce amount precision migration.
drop table if exists public.refund_records cascade;
drop table if exists public.payment_transactions cascade;
drop table if exists public.order_items cascade;
drop table if exists public.orders cascade;

create table public.orders (
  id uuid primary key,
  subtotal numeric(12,2) not null,
  tax_total numeric(12,2) not null default 0,
  shipping_total numeric(12,2) not null default 0,
  discount_total numeric(12,2) not null default 0,
  grand_total numeric(12,2) not null
);
create table public.order_items (
  id uuid primary key,
  unit_price numeric(12,2) not null,
  line_total numeric(12,2) not null
);
create table public.payment_transactions (
  id uuid primary key,
  amount numeric(12,2) not null
);
create table public.refund_records (
  id uuid primary key,
  amount numeric(12,2) not null
);
