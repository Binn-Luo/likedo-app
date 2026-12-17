# Production runtime gap audit (2026-12-17)

Repository: `Binn-Luo/likedo-app`  
Production Supabase project: `fjrqkucfylfxmsyvvfvq`  
Branch inspected: `main`  
Inspection mode: read-only. No production SQL writes, migrations, Edge Function deployments, Auth changes, order operations, or payment operations were performed.

> This report distinguishes migration-ledger gaps from verified runtime-schema gaps. A migration absent from the ledger does not by itself prove that every object in that migration is absent: several checkout/after-sales objects are already present in production.

## 1. Migration ledger comparison

- Migration files in `main`: **52**
- Versions recorded in production migration ledger: **35**
- Repository migration files not recorded in production: **17**
- Production ledger versions missing from repository: **0**

Unrecorded repository migration files:

1. `20261214010100_checkout_order_reservations.sql`
2. `20261214010200_commerce_after_sales_foundation.sql`
3. `20261214010300_commerce_after_sales_open_request_guard.sql`
4. `20261214010400_commerce_after_sales_exact_amount_rpc.sql`
5. `20261214010500_after_sales_remaining_quantity_guard.sql`
6. `20261214020000_customer_refund_requests.sql`
7. `20261214020100_payment_provider_event_ledger.sql`
8. `20261214020200_payment_intent_foundation.sql`
9. `20261214020300_order_pricing_engine.sql`
10. `20261214020400_payment_intent_transaction_link.sql`
11. `20261216070000_require_sku_for_variant_products.sql`
12. `20261216073000_add_private_post_drafts.sql`
13. `20261216090000_add_multi_media_post_drafts.sql`
14. `20261216100000_add_post_collections.sql`
15. `20261216110000_allow_cart_owners_to_read_unavailable_products.sql`
16. `20261216120000_atomic_seller_order_fulfillment.sql`
17. `20261217100000_add_per_member_conversation_read_position.sql`

## 2. Verified production schema gaps

Read-only catalog queries confirmed these relations are absent:

- `payment_intents`
- `payment_provider_events`
- `order_pricing_quotes`
- `commerce_currency_metadata`
- `commerce_product_tax_categories`
- `commerce_tax_rules`
- `commerce_shipping_rates`
- `customer_refund_requests`
- `post_drafts`
- `post_draft_media`
- `post_collections`
- `post_collection_items`

Read-only column inspection confirmed `public.conversation_members.last_read_at` is absent. The table currently contains `conversation_id`, `user_id`, and `joined_at`.

The `orders` table already has `reservation_expires_at`, `reservation_released_at`, and `pricing_status`; `order_items` already has `variant_id`. These objects exist despite the corresponding candidate migration versions not being recorded. Do not replay or blindly apply those migrations without comparing their full SQL against the live schema.

## 3. Verified database function gaps and presence

The following functions were **not found** in the production catalog:

- `create_payment_intent`
- `finalize_order_pricing`
- `apply_verified_payment_provider_event`
- `link_payment_transaction_to_intent`
- `seller_update_order_fulfillment`
- `save_post_collection`

The following functions **were found** in production:

- `checkout_create_orders`
- `release_expired_checkout_reservations`
- `customer_cancel_checkout_order`
- `create_order_return_request`
- `customer_request_refund`

This confirms the production database is a mixed state: some behavior from unrecorded candidate migrations is already present, while other dependent objects are definitely absent.

### Critical checkout integrity difference: required SKU check is not deployed

A read-only `pg_get_functiondef('public.checkout_create_orders(uuid,uuid,text)')` inspection confirmed the production checkout RPC handles a selected `variant_id`, but when `variant_id IS NULL` it immediately validates and decrements parent-product stock. It does **not** check whether that product has any `product_variants`.

The repository candidate migration `20261216070000_require_sku_for_variant_products.sql` adds this missing guard and raises `VARIANT_REQUIRED` whenever a product has variants but the cart row has no selected SKU. That migration version is not recorded in production, and the live RPC definition does not contain the guard.

**Risk:** a variant product may be checked out against the parent product's stock and base price instead of a selected SKU's price and inventory. Treat variant-product checkout as blocked until this exact RPC change is validated in isolation and safely deployed. Do not assume that the presence of `order_items.variant_id` alone enforces the SKU requirement.

## 4. Deployed Edge Function inventory

Production currently reports these ACTIVE functions (all with JWT verification enabled):

| Function | Version |
|---|---:|
| `order-after-sales` | 4 |
| `customer-request-refund` | 2 |
| `seller-orders` | 2 |
| `checkout-cancel-order` | 1 |
| `checkout-create-order` | 1 |

The following functions exist in repository source but were **not** in the production deployment inventory:

- `order-finalize-pricing`
- `payment-intent-create`
- `airwallex-webhook`

Therefore, the current Flutter checkout's final-pricing call cannot be treated as production-ready. The payment-intent and Airwallex webhook source code is not deployed, and the production database lacks the backing payment-intent and provider-event tables/functions.

## 5. Feature readiness assessment

| Capability | Production evidence | Status |
|---|---|---|
| Cart and order creation | Checkout Edge Function and RPC exist | Partial |
| Inventory reservation/cancellation | Reservation columns and release/cancel RPCs exist | Partial; migration history needs reconciliation |
| Final tax/shipping quote | Pricing tables and `finalize_order_pricing` absent; Edge Function absent | Not ready |
| Payment intent | Table and RPC absent; Edge Function absent | Not ready |
| Verified provider webhook | Event ledger table/RPC absent; webhook not deployed | Not ready |
| Refund request intake | Edge Function and RPC exist | Request intake only; not a provider refund |
| Per-member group read receipts | `last_read_at` absent | Not ready |
| Private drafts and draft media | Tables absent | Not ready |
| Post collections | Tables and save RPC absent | Not ready |
| Atomic seller fulfillment | RPC absent; deployed seller-orders is v2 | Candidate code not deployed |

## 6. CI status at inspection

Workflow run for commit `243e2d72ba304f07eb601170fae9326739d48d38`:

- Flutter Analyze: passed
- Flutter tests: passed
- Android debug APK build: in progress at the time of inspection
- Android emulator smoke test: waits on the validate job; not yet verified in this run
- Actions versions: checkout v5, upload-artifact v6, download-artifact v6

Run: https://github.com/Binn-Luo/likedo-app/actions/runs/49978286627

Do not call this run fully green until every required job reaches a terminal successful conclusion.

## 7. Required safe remediation order

1. Preserve the production database as read-only while reconciling the 17 unrecorded migrations against actual schema, functions, triggers, policies, grants, and data.
2. Validate the candidate migrations in an isolated non-production database. Do not apply the files as a batch to production.
3. Resolve migration ordering and idempotency, especially the migrations that alter checkout, after-sales, pricing, and payment functions.
4. Add integration tests for checkout idempotency, SKU/stock contention, pricing fail-closed behavior, payment event replay/out-of-order delivery, refund boundaries, and per-member read receipts.
5. Deploy server functions only after the backing schema is validated and the payment provider's sandbox contract is selected and tested.
6. Keep real payments, refunds, production migrations, Auth changes, and production Edge Function deployments blocked until explicitly authorized as separate actions.

## 8. Safety statement

All production checks recorded in this document were metadata/catalog reads only. No production database writes, migration applications, Edge Function deployments, Auth setting changes, orders, payments, refunds, or inventory mutations were performed.
