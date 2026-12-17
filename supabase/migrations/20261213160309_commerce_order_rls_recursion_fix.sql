drop policy if exists "customers and involved sellers read order headers" on public.orders;
create policy "customers read own order headers"
  on public.orders for select to authenticated
  using (customer_id = (select auth.uid()));