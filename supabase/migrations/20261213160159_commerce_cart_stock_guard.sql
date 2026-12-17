drop policy if exists "users add own purchasable cart items" on public.cart_items;
create policy "users add own purchasable cart items"
  on public.cart_items for insert to authenticated with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.products p
      where p.id = product_id and p.status = 'active'
        and (variant_id is not null or quantity <= p.stock_quantity)
    )
    and (variant_id is null or exists (
      select 1 from public.product_variants v
      where v.id = variant_id and v.product_id = product_id
        and v.is_active = true and quantity <= v.stock_quantity
    ))
  );
drop policy if exists "users update own cart" on public.cart_items;
create policy "users update own cart"
  on public.cart_items for update to authenticated
  using (user_id = (select auth.uid()))
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.products p
      where p.id = product_id and p.status = 'active'
        and (variant_id is not null or quantity <= p.stock_quantity)
    )
    and (variant_id is null or exists (
      select 1 from public.product_variants v
      where v.id = variant_id and v.product_id = product_id
        and v.is_active = true and quantity <= v.stock_quantity
    ))
  );