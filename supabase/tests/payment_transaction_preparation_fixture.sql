create role anon;
create role authenticated;
create role service_role;

create table public.orders (
  id uuid primary key,
  customer_id uuid not null,
  order_status text not null,
  pricing_status text not null,
  reservation_released_at timestamptz,
  reservation_expires_at timestamptz,
  currency text not null,
  grand_total numeric(20,4) not null
);

create table public.payment_transactions (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id),
  customer_id uuid not null,
  provider text not null,
  provider_payment_id text,
  amount numeric(20,4) not null check (amount > 0),
  currency text not null,
  payment_status text not null default 'created',
  idempotency_key text not null unique,
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index payment_transactions_provider_payment_uidx
  on public.payment_transactions(provider, provider_payment_id)
  where provider_payment_id is not null;

create table public.payment_intents (
  id uuid primary key,
  order_id uuid not null references public.orders(id),
  customer_id uuid not null,
  amount numeric(20,4) not null check (amount > 0),
  currency text not null,
  provider text,
  provider_intent_id text,
  payment_transaction_id uuid references public.payment_transactions(id),
  status text not null default 'created',
  idempotency_key text not null unique,
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index payment_intents_payment_transaction_uidx
  on public.payment_intents(payment_transaction_id)
  where payment_transaction_id is not null;
