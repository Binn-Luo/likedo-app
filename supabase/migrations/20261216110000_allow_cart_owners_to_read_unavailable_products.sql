-- Keep a buyer's own cart rows visible after a seller archives or unpublishes a product.
-- This lets the cart explain the unavailable item and lets the buyer remove it.
-- The cart_items SELECT policy is owner-scoped and does not query products, avoiding RLS recursion.

drop policy if exists "authenticated users read catalog and own products" on public.products;

create policy "authenticated users read catalog own products and own cart items"
  on public.products
  for select
  to authenticated
  using (
    status = 'active'
    or seller_id = (select auth.uid())
    or exists (
      select 1
      from public.cart_items c
      where c.product_id = products.id
        and c.user_id = (select auth.uid())
    )
  );
