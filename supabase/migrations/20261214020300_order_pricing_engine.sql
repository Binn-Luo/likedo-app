-- Configurable, fail-closed order pricing foundation.
-- Tax and shipping values must be configured by trusted operations for each jurisdiction/seller.
-- No rates are seeded: the system must never invent a tax or delivery charge.

create table if not exists public.commerce_currency_metadata (
  currency text primary key check (currency ~ '^[A-Z]{3}$'),
  minor_unit smallint not null check (minor_unit between 0 and 4),
  is_active boolean not null default true,
  updated_at timestamptz not null default now()
);

create table if not exists public.commerce_tax_rules (
  id uuid primary key default gen_random_uuid(),
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  region_code text,
  postal_code_prefix text,
  tax_category text not null default 'unclassified',
  tax_rate numeric(12,8) not null check (tax_rate between 0 and 1),
  tax_shipping boolean not null default false,
  priority integer not null default 0,
  effective_from timestamptz not null default now(),
  effective_until timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  check (effective_until is null or effective_until > effective_from)
);

create index if not exists commerce_tax_rules_lookup_idx
  on public.commerce_tax_rules(country_code, tax_category, is_active, effective_from desc);

create table if not exists public.commerce_shipping_rates (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete restrict,
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  region_code text,
  postal_code_prefix text,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  base_fee numeric not null default 0 check (base_fee >= 0),
  per_item_fee numeric not null default 0 check (per_item_fee >= 0),
  free_shipping_threshold numeric check (free_shipping_threshold is null or free_shipping_threshold >= 0),
  priority integer not null default 0,
  effective_from timestamptz not null default now(),
  effective_until timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  check (effective_until is null or effective_until > effective_from)
);

create index if not exists commerce_shipping_rates_lookup_idx
  on public.commerce_shipping_rates(seller_id, country_code, currency, is_active, effective_from desc);

create table if not exists public.commerce_product_tax_categories (
  product_id uuid primary key references public.products(id) on delete cascade,
  tax_category text not null check (length(btrim(tax_category)) between 1 and 80),
  updated_at timestamptz not null default now()
);

alter table public.order_items
  add column if not exists tax_category_snapshot text;

update public.order_items oi
set tax_category_snapshot = coalesce(m.tax_category, 'unclassified')
from public.products p
left join public.commerce_product_tax_categories m on m.product_id = p.id
where oi.product_id = p.id;

update public.order_items
set tax_category_snapshot = 'unclassified'
where tax_category_snapshot is null;

alter table public.order_items
  alter column tax_category_snapshot set default 'unclassified',
  alter column tax_category_snapshot set not null;

create or replace function public.snapshot_order_item_tax_category()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_category text;
begin
  if new.product_id is not null then
    select m.tax_category into v_category
    from public.commerce_product_tax_categories m
    where m.product_id = new.product_id;
    if not found then
      v_category := 'unclassified';
    end if;
    new.tax_category_snapshot := coalesce(v_category, 'unclassified');
  else
    new.tax_category_snapshot := 'unclassified';
  end if;
  return new;
end;
$function$;

drop trigger if exists order_items_tax_category_snapshot on public.order_items;
create trigger order_items_tax_category_snapshot
before insert or update of product_id on public.order_items
for each row execute function public.snapshot_order_item_tax_category();

create table if not exists public.order_pricing_quotes (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  customer_id uuid not null references auth.users(id) on delete restrict,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  subtotal numeric not null check (subtotal >= 0),
  shipping_total numeric not null check (shipping_total >= 0),
  tax_total numeric not null check (tax_total >= 0),
  discount_total numeric not null check (discount_total >= 0),
  grand_total numeric not null check (grand_total >= 0),
  quote_snapshot jsonb not null,
  status text not null default 'finalized' check (status in ('finalized','superseded','expired')),
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);

create index if not exists order_pricing_quotes_order_created_idx
  on public.order_pricing_quotes(order_id, created_at desc);

alter table public.commerce_currency_metadata enable row level security;
alter table public.commerce_product_tax_categories enable row level security;
alter table public.commerce_tax_rules enable row level security;
alter table public.commerce_shipping_rates enable row level security;
alter table public.order_pricing_quotes enable row level security;

revoke all on public.commerce_currency_metadata, public.commerce_product_tax_categories, public.commerce_tax_rules,
  public.commerce_shipping_rates, public.order_pricing_quotes
  from public, anon, authenticated;
grant select, insert, update, delete on public.commerce_currency_metadata,
  public.commerce_product_tax_categories, public.commerce_tax_rules, public.commerce_shipping_rates to service_role;
grant select, insert, update on public.order_pricing_quotes to service_role;

revoke all on function public.snapshot_order_item_tax_category() from public, anon, authenticated;
grant execute on function public.snapshot_order_item_tax_category() to service_role;

create or replace function public.finalize_order_pricing(
  p_customer_id uuid,
  p_order_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders%rowtype;
  v_address jsonb;
  v_country text;
  v_region text;
  v_postal text;
  v_minor_unit integer;
  v_subtotal numeric := 0;
  v_shipping numeric := 0;
  v_tax numeric := 0;
  v_discount numeric := 0;
  v_grand_total numeric := 0;
  v_seller record;
  v_rate public.commerce_shipping_rates%rowtype;
  v_tax_rule public.commerce_tax_rules%rowtype;
  v_category record;
  v_category_shipping numeric;
  v_category_tax_base numeric;
  v_category_tax numeric;
  v_category_tax_breakdown jsonb := '[]'::jsonb;
  v_shipping_breakdown jsonb := '[]'::jsonb;
  v_quote public.order_pricing_quotes%rowtype;
  v_quote_snapshot jsonb;
  v_now timestamptz := now();
begin
  if p_customer_id is null or p_order_id is null then
    raise exception 'INVALID_PRICING_REQUEST' using errcode = '22023';
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id and customer_id = p_customer_id
  for update;

  if not found then
    raise exception 'ORDER_NOT_FOUND' using errcode = 'P0002';
  end if;

  -- Validate the live order and inventory hold before returning even a previously
  -- finalized quote. Expiry jobs may cancel an order after its quote was created.
  if v_order.order_status <> 'pending_payment' then
    raise exception 'ORDER_NOT_PAYABLE' using errcode = '22023';
  end if;
  if v_order.reservation_released_at is not null
     or v_order.reservation_expires_at is null
     or v_order.reservation_expires_at <= v_now then
    raise exception 'ORDER_RESERVATION_EXPIRED' using errcode = '22023';
  end if;

  if v_order.pricing_status = 'finalized' then
    select * into v_quote
    from public.order_pricing_quotes
    where order_id = p_order_id and status = 'finalized'
    order by created_at desc
    limit 1;
    if found then
      return jsonb_build_object(
        'quote_id', v_quote.id,
        'order_id', v_quote.order_id,
        'currency', v_quote.currency,
        'subtotal', v_quote.subtotal,
        'shipping_total', v_quote.shipping_total,
        'tax_total', v_quote.tax_total,
        'discount_total', v_quote.discount_total,
        'grand_total', v_quote.grand_total,
        'expires_at', v_quote.expires_at,
        'reused', true,
        'breakdown', v_quote.quote_snapshot
      );
    end if;
    raise exception 'FINALIZED_ORDER_QUOTE_MISSING' using errcode = 'P0001';
  end if;

  v_address := v_order.shipping_address_snapshot;
  v_country := upper(btrim(coalesce(v_address->>'country_code', '')));
  v_region := nullif(upper(btrim(coalesce(v_address->>'state_region', ''))), '');
  v_postal := nullif(upper(btrim(coalesce(v_address->>'postal_code', ''))), '');
  if v_country !~ '^[A-Z]{2}$' then
    raise exception 'SHIPPING_COUNTRY_REQUIRED' using errcode = '22023';
  end if;

  select minor_unit into v_minor_unit
  from public.commerce_currency_metadata
  where currency = upper(btrim(v_order.currency::text))
    and is_active = true;
  if not found then
    raise exception 'CURRENCY_METADATA_NOT_CONFIGURED' using errcode = '22023';
  end if;

  select coalesce(sum(line_total), 0) into v_subtotal
  from public.order_items
  where order_id = p_order_id;
  if v_subtotal <= 0 then
    raise exception 'ORDER_HAS_NO_PRICED_ITEMS' using errcode = '22023';
  end if;

  -- A configured shipping rule is required for every seller in this order.
  for v_seller in
    select seller_id, sum(line_total) as seller_subtotal, sum(quantity)::integer as item_count
    from public.order_items
    where order_id = p_order_id
    group by seller_id
    order by seller_id
  loop
    select * into v_rate
    from public.commerce_shipping_rates r
    where r.seller_id = v_seller.seller_id
      and r.country_code = v_country
      and r.currency = upper(btrim(v_order.currency::text))
      and r.is_active = true
      and r.effective_from <= v_now
      and (r.effective_until is null or r.effective_until > v_now)
      and (r.region_code is null or upper(r.region_code) = v_region)
      and (r.postal_code_prefix is null or (v_postal is not null and v_postal like upper(r.postal_code_prefix) || '%'))
    order by
      (r.postal_code_prefix is not null) desc,
      length(r.postal_code_prefix) desc nulls last,
      (r.region_code is not null) desc,
      r.priority desc,
      r.effective_from desc
    limit 1;

    if not found then
      raise exception 'SHIPPING_RATE_NOT_CONFIGURED' using errcode = '22023';
    end if;

    if v_rate.free_shipping_threshold is not null
       and v_seller.seller_subtotal >= v_rate.free_shipping_threshold then
      v_category_shipping := 0;
    else
      v_category_shipping := round(
        v_rate.base_fee + (v_rate.per_item_fee * v_seller.item_count),
        v_minor_unit
      );
    end if;
    v_shipping := v_shipping + v_category_shipping;
    v_shipping_breakdown := v_shipping_breakdown || jsonb_build_array(jsonb_build_object(
      'seller_id', v_seller.seller_id,
      'item_count', v_seller.item_count,
      'seller_subtotal', v_seller.seller_subtotal,
      'shipping_fee', v_category_shipping,
      'rate_id', v_rate.id
    ));
  end loop;

  -- Tax is calculated per snapshotted product tax category. Shipping is allocated
  -- proportionally to category subtotal to avoid charging the full shipping tax base twice.
  for v_category in
    select tax_category_snapshot as tax_category, sum(line_total) as category_subtotal
    from public.order_items
    where order_id = p_order_id
    group by tax_category_snapshot
    order by tax_category_snapshot
  loop
    select * into v_tax_rule
    from public.commerce_tax_rules r
    where r.country_code = v_country
      and r.tax_category = v_category.tax_category
      and r.is_active = true
      and r.effective_from <= v_now
      and (r.effective_until is null or r.effective_until > v_now)
      and (r.region_code is null or upper(r.region_code) = v_region)
      and (r.postal_code_prefix is null or (v_postal is not null and v_postal like upper(r.postal_code_prefix) || '%'))
    order by
      (r.postal_code_prefix is not null) desc,
      length(r.postal_code_prefix) desc nulls last,
      (r.region_code is not null) desc,
      r.priority desc,
      r.effective_from desc
    limit 1;

    if not found then
      raise exception 'TAX_RULE_NOT_CONFIGURED' using errcode = '22023';
    end if;

    v_category_shipping := round(
      v_shipping * v_category.category_subtotal / v_subtotal,
      v_minor_unit
    );
    v_category_tax_base := v_category.category_subtotal;
    if v_tax_rule.tax_shipping then
      v_category_tax_base := v_category_tax_base + v_category_shipping;
    end if;
    v_category_tax := round(v_category_tax_base * v_tax_rule.tax_rate, v_minor_unit);
    v_tax := v_tax + v_category_tax;
    v_category_tax_breakdown := v_category_tax_breakdown || jsonb_build_array(jsonb_build_object(
      'tax_category', v_category.tax_category,
      'taxable_subtotal', v_category.category_subtotal,
      'allocated_shipping', case when v_tax_rule.tax_shipping then v_category_shipping else 0 end,
      'tax_rate', v_tax_rule.tax_rate,
      'tax_amount', v_category_tax,
      'rule_id', v_tax_rule.id
    ));
  end loop;

  v_discount := coalesce(v_order.discount_total, 0);
  v_grand_total := round(v_subtotal + v_shipping + v_tax - v_discount, v_minor_unit);
  if v_grand_total <= 0 then
    raise exception 'INVALID_FINAL_ORDER_TOTAL' using errcode = '22023';
  end if;

  v_quote_snapshot := jsonb_build_object(
    'country_code', v_country,
    'region_code', v_region,
    'postal_code', v_postal,
    'shipping', v_shipping_breakdown,
    'tax', v_category_tax_breakdown,
    'currency_minor_unit', v_minor_unit,
    'calculated_at', v_now
  );

  insert into public.order_pricing_quotes (
    order_id, customer_id, currency, subtotal, shipping_total, tax_total,
    discount_total, grand_total, quote_snapshot, expires_at
  ) values (
    p_order_id, p_customer_id, upper(btrim(v_order.currency::text)),
    v_subtotal, v_shipping, v_tax, v_discount, v_grand_total,
    v_quote_snapshot, v_order.reservation_expires_at
  ) returning * into v_quote;

  update public.orders
  set subtotal = v_subtotal,
      shipping_total = v_shipping,
      tax_total = v_tax,
      grand_total = v_grand_total,
      pricing_status = 'finalized',
      updated_at = v_now
  where id = p_order_id;

  return jsonb_build_object(
    'quote_id', v_quote.id,
    'order_id', p_order_id,
    'currency', v_quote.currency,
    'subtotal', v_subtotal,
    'shipping_total', v_shipping,
    'tax_total', v_tax,
    'discount_total', v_discount,
    'grand_total', v_grand_total,
    'expires_at', v_quote.expires_at,
    'reused', false,
    'breakdown', v_quote_snapshot
  );
end;
$$;

revoke all on function public.finalize_order_pricing(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.finalize_order_pricing(uuid, uuid)
  to service_role;

comment on table public.commerce_tax_rules is
  'Trusted, effective-dated tax configuration by jurisdiction and product tax category. No default tax rates are assumed.';
comment on table public.commerce_shipping_rates is
  'Trusted, effective-dated seller shipping rates by destination and currency. No default shipping fees are assumed.';
comment on function public.finalize_order_pricing(uuid, uuid) is
  'Finalizes a buyer-owned pending order only when currency, tax and per-seller shipping configuration exist; fails closed otherwise.';
