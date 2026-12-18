create role anon;
create role authenticated;
create role service_role;
create schema auth;
create table public.orders (
 id uuid primary key, customer_id uuid not null, order_status text not null,
 pricing_status text not null, reservation_released_at timestamptz,
 reservation_expires_at timestamptz, currency text not null, grand_total numeric not null,
 updated_at timestamptz not null default now()
);
create table public.payment_transactions (
 id uuid primary key default gen_random_uuid(), order_id uuid not null references public.orders(id),
 customer_id uuid not null, provider text not null, provider_payment_id text,
 amount numeric not null, currency text not null, payment_status text not null,
 verified_at timestamptz, updated_at timestamptz not null default now()
);
