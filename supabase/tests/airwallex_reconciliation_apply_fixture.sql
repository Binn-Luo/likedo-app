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
  currency char(3) not null,
  grand_total numeric(20,4) not null,
  updated_at timestamptz not null default now()
);

create table public.payment_transactions (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id),
  customer_id uuid not null,
  provider text not null,
  provider_payment_id text,
  amount numeric(20,4) not null,
  currency char(3) not null,
  payment_status text not null,
  verified_at timestamptz,
  updated_at timestamptz not null default now()
);

create table public.payment_intents (
  id uuid primary key,
  order_id uuid not null references public.orders(id),
  customer_id uuid not null,
  amount numeric(20,4) not null,
  currency text not null,
  provider text,
  provider_intent_id text,
  payment_transaction_id uuid not null unique references public.payment_transactions(id),
  status text not null,
  updated_at timestamptz not null default now()
);

create table public.payment_provider_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  provider_event_id text not null,
  provider_payment_id text not null,
  payment_transaction_id uuid not null references public.payment_transactions(id),
  payment_attempt_id uuid,
  event_type text not null,
  resulting_payment_status text,
  resulting_attempt_status text,
  amount numeric(20,4) not null,
  currency char(3) not null,
  payload_sha256 text not null,
  provider_occurred_at timestamptz,
  received_at timestamptz not null default now()
);
