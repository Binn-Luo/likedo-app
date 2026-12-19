-- Disposable PostgreSQL fixture for refund request hardening tests.
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then create role service_role nologin bypassrls; end if;
end $$;

create table public.profiles (id uuid primary key);
create table public.orders (
  id uuid primary key,
  customer_id uuid not null references public.profiles(id),
  currency char(3) not null,
  order_status text not null
);
create table public.payment_transactions (
  id uuid primary key,
  order_id uuid not null references public.orders(id),
  customer_id uuid not null references public.profiles(id),
  amount numeric(12,2) not null,
  currency char(3) not null,
  payment_status text not null,
  verified_at timestamptz
);
create table public.refund_records (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id),
  payment_transaction_id uuid not null references public.payment_transactions(id),
  customer_id uuid not null references public.profiles(id),
  amount numeric(12,2) not null,
  currency char(3) not null,
  reason_code text not null,
  refund_status text not null,
  provider_refund_id text,
  idempotency_key text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
grant usage on schema public to anon, authenticated, service_role;
grant select, insert, update on public.refund_records to service_role;
grant select on public.refund_records to authenticated;

insert into public.profiles(id) values
 ('10000000-0000-0000-0000-000000000001'),
 ('10000000-0000-0000-0000-000000000002');

insert into public.orders(id,customer_id,currency,order_status) values
 ('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','USD','paid'),
 ('20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001','USD','pending_payment'),
 ('20000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000001','EUR','paid'),
 ('20000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000002','USD','paid');

insert into public.payment_transactions(id,order_id,customer_id,amount,currency,payment_status,verified_at) values
 ('30000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001',100,'USD','succeeded',now()),
 ('30000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001',100,'USD','succeeded',now()),
 ('30000000-0000-0000-0000-000000000003','20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001',100,'USD','succeeded',null),
 ('30000000-0000-0000-0000-000000000004','20000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000001',100,'USD','succeeded',now()),
 ('30000000-0000-0000-0000-000000000005','20000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000002',100,'USD','succeeded',now());
