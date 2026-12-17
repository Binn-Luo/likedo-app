
create table public.product_categories (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name_zh text not null,
  name_en text not null,
  sort_order integer not null default 0 check (sort_order >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete restrict,
  category_id uuid references public.product_categories(id) on delete set null,
  title text not null check (char_length(trim(title)) between 1 and 160),
  description text not null default '' check (char_length(description) <= 10000),
  currency char(3) not null default 'USD' check (currency ~ '^[A-Z]{3}$'),
  price numeric(12,2) not null check (price >= 0),
  compare_at_price numeric(12,2) check (compare_at_price is null or compare_at_price >= price),
  stock_quantity integer not null default 0 check (stock_quantity >= 0),
  cover_image_url text,
  image_urls text[] not null default '{}',
  status text not null default 'draft' check (status in ('draft','active','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index products_active_created_idx on public.products(status, created_at desc) where status = 'active';
create index products_seller_idx on public.products(seller_id, created_at desc);
create index products_category_idx on public.products(category_id, created_at desc);

create table public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  sku text,
  title text not null check (char_length(trim(title)) between 1 and 120),
  price numeric(12,2) check (price is null or price >= 0),
  stock_quantity integer not null default 0 check (stock_quantity >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique(product_id, sku)
);
create index product_variants_product_idx on public.product_variants(product_id);

create table public.cart_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  variant_id uuid references public.product_variants(id) on delete set null,
  quantity integer not null default 1 check (quantity between 1 and 99),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint cart_variant_product_match check (variant_id is null or product_id is not null)
);
create unique index cart_items_unique_selection
  on public.cart_items(user_id, product_id, coalesce(variant_id, '00000000-0000-0000-0000-000000000000'::uuid));
create index cart_items_user_updated_idx on public.cart_items(user_id, updated_at desc);

alter table public.product_categories enable row level security;
alter table public.products enable row level security;
alter table public.product_variants enable row level security;
alter table public.cart_items enable row level security;

create policy "active product categories are public"
  on public.product_categories for select to anon, authenticated using (is_active = true);
create policy "active products are public"
  on public.products for select to anon, authenticated using (status = 'active');
create policy "sellers read own products"
  on public.products for select to authenticated using (seller_id = (select auth.uid()));
create policy "sellers create own products"
  on public.products for insert to authenticated with check (seller_id = (select auth.uid()));
create policy "sellers update own products"
  on public.products for update to authenticated
  using (seller_id = (select auth.uid()))
  with check (seller_id = (select auth.uid()));
create policy "sellers delete own draft products"
  on public.products for delete to authenticated
  using (seller_id = (select auth.uid()) and status = 'draft');

create policy "active variants are public"
  on public.product_variants for select to anon, authenticated
  using (is_active = true and exists (
    select 1 from public.products p where p.id = product_id and p.status = 'active'
  ));
create policy "sellers manage own variants"
  on public.product_variants for all to authenticated
  using (exists (select 1 from public.products p where p.id = product_id and p.seller_id = (select auth.uid())))
  with check (exists (select 1 from public.products p where p.id = product_id and p.seller_id = (select auth.uid())));

create policy "users read own cart"
  on public.cart_items for select to authenticated using (user_id = (select auth.uid()));
create policy "users add own purchasable cart items"
  on public.cart_items for insert to authenticated with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.products p where p.id = product_id and p.status = 'active')
    and (variant_id is null or exists (
      select 1 from public.product_variants v
      where v.id = variant_id and v.product_id = product_id and v.is_active = true
    ))
  );
create policy "users update own cart"
  on public.cart_items for update to authenticated
  using (user_id = (select auth.uid()))
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.products p where p.id = product_id and p.status = 'active')
    and (variant_id is null or exists (
      select 1 from public.product_variants v
      where v.id = variant_id and v.product_id = product_id and v.is_active = true
    ))
  );
create policy "users remove own cart items"
  on public.cart_items for delete to authenticated using (user_id = (select auth.uid()));

grant select on public.product_categories, public.products, public.product_variants to anon, authenticated;
grant insert, update, delete on public.products, public.product_variants to authenticated;
grant select, insert, update, delete on public.cart_items to authenticated;
grant select on public.cart_items to anon;

insert into public.product_categories (slug, name_zh, name_en, sort_order) values
 ('electronics','数码电子','Electronics',10),
 ('fashion','服饰鞋包','Fashion',20),
 ('beauty','美妆个护','Beauty',30),
 ('home','家居生活','Home & Living',40),
 ('food','食品饮料','Food & Drinks',50),
 ('sports','运动户外','Sports & Outdoors',60),
 ('books','图书文具','Books & Stationery',70),
 ('other','其他','Other',80)
on conflict (slug) do nothing;
