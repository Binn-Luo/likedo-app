-- Disposable PostgreSQL fixture for Airwallex refund webhook application tests.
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
  provider text not null,
  provider_payment_id text,
  amount numeric(12,4) not null,
  currency char(3) not null,
  payment_status text not null,
  verified_at timestamptz
);
create table public.refund_records (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id),
  payment_transaction_id uuid not null references public.payment_transactions(id),
  customer_id uuid not null references public.profiles(id),
  amount numeric(12,4) not null,
  currency char(3) not null,
  reason_code text not null,
  refund_status text not null default 'requested'
    constraint refund_records_refund_status_check
    check (refund_status in ('requested','approved','processing','succeeded','rejected','failed')),
  provider_refund_id text,
  idempotency_key text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

grant usage on schema public to anon, authenticated, service_role;
grant select, insert, update on public.refund_records to service_role;

insert into public.profiles(id) values
 ('10000000-0000-0000-0000-000000000001'),
 ('10000000-0000-0000-0000-000000000002');

insert into public.orders(id,customer_id,currency,order_status) values
 ('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','USD','paid'),
 ('20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001','USD','paid');

insert into public.payment_transactions(
  id,order_id,customer_id,provider,provider_payment_id,amount,currency,payment_status,verified_at
) values
 ('30000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','airwallex','int_123',100,'USD','succeeded',now()),
 ('30000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','airwallex','int_456',100,'USD','succeeded',now());

insert into public.refund_records(
  id,order_id,payment_transaction_id,customer_id,amount,currency,reason_code,
  refund_status,provider_refund_id,idempotency_key
) values
 ('40000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001',25,'USD','damaged_item','approved','rfd_123','refund-approved-0001'),
 ('40000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001',15,'USD','missing_item','requested','rfd_456','refund-requested-0002'),
 ('40000000-0000-0000-0000-000000000003','20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001',10,'USD','wrong_item','approved','rfd_789','refund-approved-0003');
