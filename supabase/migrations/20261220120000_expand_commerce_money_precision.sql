-- Preserve the full precision required by commerce_currency_metadata.minor_unit (0..4).
-- The previous numeric(12,2) columns silently rounded JPY/KWD and other currencies
-- before pricing and payment validation could use the configured currency precision.
-- Widening numeric typmods is forward-only and preserves existing values.
alter table public.orders
  alter column subtotal type numeric(20,4) using subtotal::numeric(20,4),
  alter column tax_total type numeric(20,4) using tax_total::numeric(20,4),
  alter column shipping_total type numeric(20,4) using shipping_total::numeric(20,4),
  alter column discount_total type numeric(20,4) using discount_total::numeric(20,4),
  alter column grand_total type numeric(20,4) using grand_total::numeric(20,4);

alter table public.order_items
  alter column unit_price type numeric(20,4) using unit_price::numeric(20,4),
  alter column line_total type numeric(20,4) using line_total::numeric(20,4);

alter table public.payment_transactions
  alter column amount type numeric(20,4) using amount::numeric(20,4);

alter table public.refund_records
  alter column amount type numeric(20,4) using amount::numeric(20,4);

comment on column public.orders.grand_total is
  'Order total stored with four decimal places to support currencies with up to four configured minor-unit digits.';
comment on column public.payment_transactions.amount is
  'Payment amount stored with four decimal places; validate the actual currency minor unit before provider calls.';
