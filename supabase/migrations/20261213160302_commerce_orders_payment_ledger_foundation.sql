create table public.orders (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete restrict,
  order_number text not null unique,
  currency char(3) not null check (currency ~ '^[A-Z]{3}$'),
  subtotal numeric(12,2) not null check (subtotal >= 0),
  tax_total numeric(12,2) not null default 0 check (tax_total >= 0),
  shipping_total numeric(12,2) not null default 0 check (shipping_total >= 0),
  discount_total numeric(12,2) not null default 0 check (discount_total >= 0),
  grand_total numeric(12,2) not null check (grand_total >= 0),
  order_status text not null default 'pending_payment'
    check (order_status in ('pending_payment','paid','processing','shipped','delivered','cancelled','partially_refunded','refunded','disputed')),
  idempotency_key text not null unique,
  placed_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index orders_customer_placed_idx on public.orders(customer_id, placed_at desc);
create index orders_status_placed_idx on public.orders(order_status, placed_at desc);

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  seller_id uuid not null references public.profiles(id) on delete restrict,
  product_id uuid references public.products(id) on delete set null,
  product_title_snapshot text not null,
  variant_title_snapshot text,
  sku_snapshot text,
  quantity integer not null check (quantity between 1 and 99),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  line_total numeric(12,2) not null check (line_total >= 0),
  created_at timestamptz not null default now()
);
create index order_items_order_idx on public.order_items(order_id);
create index order_items_seller_idx on public.order_items(seller_id, created_at desc);

create table public.payment_transactions (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  customer_id uuid not null references public.profiles(id) on delete restrict,
  provider text not null,
  provider_payment_id text,
  amount numeric(12,2) not null check (amount > 0),
  currency char(3) not null check (currency ~ '^[A-Z]{3}$'),
  payment_status text not null default 'created'
    check (payment_status in ('created','requires_action','processing','succeeded','failed','cancelled','refunded','partially_refunded')),
  idempotency_key text not null unique,
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index payment_provider_reference_unique
  on public.payment_transactions(provider, provider_payment_id)
  where provider_payment_id is not null;
create index payment_transactions_order_idx on public.payment_transactions(order_id, created_at desc);
create index payment_transactions_customer_idx on public.payment_transactions(customer_id, created_at desc);

create table public.refund_records (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  payment_transaction_id uuid not null references public.payment_transactions(id) on delete restrict,
  customer_id uuid not null references public.profiles(id) on delete restrict,
  amount numeric(12,2) not null check (amount > 0),
  currency char(3) not null check (currency ~ '^[A-Z]{3}$'),
  reason_code text not null,
  refund_status text not null default 'requested'
    check (refund_status in ('requested','approved','processing','succeeded','rejected','failed')),
  provider_refund_id text,
  idempotency_key text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index refund_records_order_idx on public.refund_records(order_id, created_at desc);
create index refund_records_customer_idx on public.refund_records(customer_id, created_at desc);

alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.payment_transactions enable row level security;
alter table public.refund_records enable row level security;

revoke all privileges on table public.orders, public.order_items, public.payment_transactions, public.refund_records from anon, authenticated;
grant select on public.orders, public.order_items, public.payment_transactions, public.refund_records to authenticated;

create policy "customers and involved sellers read order headers"
  on public.orders for select to authenticated
  using (
    customer_id = (select auth.uid())
    or exists (select 1 from public.order_items oi where oi.order_id = id and oi.seller_id = (select auth.uid()))
  );

create policy "customers and sellers read their order lines"
  on public.order_items for select to authenticated
  using (
    seller_id = (select auth.uid())
    or exists (select 1 from public.orders o where o.id = order_id and o.customer_id = (select auth.uid()))
  );

create policy "customers read own payment transactions"
  on public.payment_transactions for select to authenticated
  using (customer_id = (select auth.uid()));

create policy "customers read own refunds"
  on public.refund_records for select to authenticated
  using (customer_id = (select auth.uid()));