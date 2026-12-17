create table public.customer_addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  recipient_name text not null check (char_length(trim(recipient_name)) between 1 and 100),
  phone text not null check (char_length(trim(phone)) between 3 and 40),
  country_code char(2) not null,
  state_region text,
  city text not null,
  district text,
  address_line1 text not null check (char_length(trim(address_line1)) between 1 and 300),
  address_line2 text,
  postal_code text,
  delivery_notes text,
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index customer_addresses_user_idx on public.customer_addresses(user_id, is_default desc, updated_at desc);
create unique index customer_addresses_one_default_per_user
  on public.customer_addresses(user_id) where is_default = true;

alter table public.customer_addresses enable row level security;
revoke all privileges on public.customer_addresses from anon;
grant select, insert, update, delete on public.customer_addresses to authenticated;

create policy "users read own delivery addresses"
  on public.customer_addresses for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "users create own delivery addresses"
  on public.customer_addresses for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "users update own delivery addresses"
  on public.customer_addresses for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "users delete own delivery addresses"
  on public.customer_addresses for delete to authenticated
  using ((select auth.uid()) = user_id);