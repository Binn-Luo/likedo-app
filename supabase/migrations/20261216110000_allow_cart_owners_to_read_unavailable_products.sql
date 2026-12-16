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


-- Preserve the selected SKU details for the owner of a cart line after the
-- seller archives the product or deactivates that variant. Other buyers still
-- cannot read inactive variants.
drop policy if exists "authenticated users read catalog and own variants" on public.product_variants;

create policy "authenticated users read catalog own variants and own cart variants"
  on public.product_variants
  for select
  to authenticated
  using (
    (
      is_active = true
      and exists (
        select 1
        from public.products p
        where p.id = product_variants.product_id
          and p.status = 'active'
      )
    )
    or exists (
      select 1
      from public.products p
      where p.id = product_variants.product_id
        and p.seller_id = (select auth.uid())
    )
    or exists (
      select 1
      from public.cart_items c
      where c.variant_id = product_variants.id
        and c.user_id = (select auth.uid())
    )
  );
