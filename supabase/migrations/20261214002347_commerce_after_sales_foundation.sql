
create table if not exists public.order_return_requests (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  order_item_id uuid not null references public.order_items(id) on delete restrict,
  customer_id uuid not null references auth.users(id) on delete restrict,
  seller_id uuid not null references auth.users(id) on delete restrict,
  request_number text not null unique default ('RA-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12))),
  requested_quantity integer not null check (requested_quantity > 0),
  requested_amount numeric not null check (requested_amount > 0),
  currency character(3) not null,
  reason_code text not null check (reason_code in ('damaged','not_as_described','wrong_item','missing_item','not_received','changed_mind','other')),
  reason_details text,
  request_status text not null default 'submitted' check (request_status in ('submitted','seller_accepted','seller_rejected','return_in_transit','return_received','approved','rejected','refund_pending','refunded','closed','cancelled')),
  seller_response text,
  resolution_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  reviewed_at timestamptz,
  closed_at timestamptz
);

create index if not exists order_return_requests_customer_created_idx
  on public.order_return_requests (customer_id, created_at desc);
create index if not exists order_return_requests_seller_status_idx
  on public.order_return_requests (seller_id, request_status, created_at desc);
create index if not exists order_return_requests_order_idx
  on public.order_return_requests (order_id);

create unique index if not exists order_return_requests_one_open_per_item_idx
  on public.order_return_requests (order_item_id)
  where request_status not in ('seller_rejected','rejected','refunded','closed','cancelled');

alter table public.order_return_requests enable row level security;
revoke all on public.order_return_requests from anon, authenticated;
grant select on public.order_return_requests to authenticated;
grant select, insert, update, delete on public.order_return_requests to service_role;

drop policy if exists "Customers and sellers can read related return requests" on public.order_return_requests;
create policy "Customers and sellers can read related return requests"
  on public.order_return_requests
  for select to authenticated
  using (customer_id = (select auth.uid()) or seller_id = (select auth.uid()));
