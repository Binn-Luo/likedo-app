drop policy if exists "active products are public" on public.products;
drop policy if exists "sellers read own products" on public.products;
create policy "active products are public"
  on public.products for select to anon using (status = 'active');
create policy "authenticated users read catalog and own products"
  on public.products for select to authenticated
  using (status = 'active' or seller_id = (select auth.uid()));

drop policy if exists "active variants are public" on public.product_variants;
drop policy if exists "sellers manage own variants" on public.product_variants;
create policy "active variants are public"
  on public.product_variants for select to anon
  using (is_active = true and exists (
    select 1 from public.products p where p.id = product_id and p.status = 'active'
  ));
create policy "authenticated users read catalog and own variants"
  on public.product_variants for select to authenticated
  using (
    (is_active = true and exists (
      select 1 from public.products p where p.id = product_id and p.status = 'active'
    ))
    or exists (
      select 1 from public.products p where p.id = product_id and p.seller_id = (select auth.uid())
    )
  );
create policy "sellers create own variants"
  on public.product_variants for insert to authenticated
  with check (exists (
    select 1 from public.products p where p.id = product_id and p.seller_id = (select auth.uid())
  ));
create policy "sellers update own variants"
  on public.product_variants for update to authenticated
  using (exists (
    select 1 from public.products p where p.id = product_id and p.seller_id = (select auth.uid())
  ))
  with check (exists (
    select 1 from public.products p where p.id = product_id and p.seller_id = (select auth.uid())
  ));
create policy "sellers delete own variants"
  on public.product_variants for delete to authenticated
  using (exists (
    select 1 from public.products p where p.id = product_id and p.seller_id = (select auth.uid())
  ));