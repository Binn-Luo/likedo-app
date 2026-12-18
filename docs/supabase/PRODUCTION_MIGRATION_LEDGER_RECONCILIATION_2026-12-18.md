# Production migration-ledger reconciliation audit (2026-12-18)

## Scope and evidence

This is a read-only inventory of the production migration ledger and the repository migration directory. It does not change the production database.

- Production project: `fjrqkucfylfxmsyvvfvq`.
- Production ledger: 35 version entries were returned by `supabase_migrations.schema_migrations`.
- Repository `main`: 52 SQL migration files under `supabase/migrations/`.
- Version comparison: 17 repository migration files have no matching version entry in the production ledger.
- The 35 recovered production migration files are recorded in `docs/supabase/PRODUCTION_MIGRATION_RECOVERY_2026-12-17.md`.
- The original foundational `001_initial_schema.sql` is still not recovered. A clean-room rebuild from zero is therefore not proven.

## Repository migrations absent from the production ledger

The following exact version files are pending from the ledger's perspective. Their absence does **not** prove their schema effects are absent. Each must be compared with live objects and data before deciding whether to apply, replace, or mark as already represented.

| Version | Migration | Initial review area |
|---|---|---|
| 20261214010100 | checkout_order_reservations | Checkout transaction, stock reservation and expiry |
| 20261214010200 | commerce_after_sales_foundation | Return / after-sales schema |
| 20261214010300 | commerce_after_sales_open_request_guard | Active after-sales request uniqueness |
| 20261214010400 | commerce_after_sales_exact_amount_rpc | Server-side refund amount calculation |
| 20261214010500 | after_sales_remaining_quantity_guard | Cumulative return quantity protection |
| 20261214020000 | customer_refund_requests | Customer refund request ledger |
| 20261214020100 | payment_provider_event_ledger | Provider webhook event idempotency |
| 20261214020200 | payment_intent_foundation | Payment intent state and constraints |
| 20261214020300 | order_pricing_engine | Server-side order pricing |
| 20261214020400 | payment_intent_transaction_link | Payment intent / order linkage |
| 20261216070000 | require_sku_for_variant_products | Variant SKU checkout guard |
| 20261216073000 | add_private_post_drafts | Private draft table |
| 20261216090000 | add_multi_media_post_drafts | Draft media table, Storage helper and bucket restrictions |
| 20261216100000 | add_post_collections | Collection schema and policies |
| 20261216110000 | allow_cart_owners_to_read_unavailable_products | Cart read policy |
| 20261216120000 | atomic_seller_order_fulfillment | Seller fulfillment transaction RPC |
| 20261217100000 | add_per_member_conversation_read_position | Per-member messaging read position |

## Confirmed audio-related live differences

Read-only production inspection on 2026-12-18 confirmed:

- `public.posts` exists and its `posts_content_type_check` does not yet include `audio`.
- `public.post_media` exists, uses `owner_id`, has a `thumbnail_path` column, and already permits `media_type = 'audio'`.
- `public.post_drafts` and `public.post_draft_media` are absent.
- `private.can_read_post_media(text)` exists but currently checks primary media paths only; it does not include `posts.thumbnail_url` or `post_media.thumbnail_path`.
- The private `post-media` bucket currently has a NULL MIME allowlist and NULL size limit. NULL means no bucket-level allowlist/limit is configured, not that audio is rejected.
- The production bucket remains private. Existing Storage policies use the private media authorization helper.

A candidate forward-only migration, `20261218100000_reconcile_audio_draft_schema.sql`, was added to the audio PR. It creates the missing draft tables and owner RLS, upgrades primary/thumbnail authorization, preserves the private bucket and adds MP3/M4A/AAC/WAV MIME types, applies the 45 MiB ceiling, and extends the observed post/draft content-type checks with audio.

This candidate passed the ephemeral PostgreSQL `production-reconciliation` job against a fixture shaped from the inspected live schema. This is not a production deployment or a full Supabase integration test.

## Why ordinary `supabase db push` is blocked

The repository has 17 migration versions absent from the production ledger. A normal push can attempt these in version order, including commerce/payment and messaging changes unrelated to audio. It is unsafe to assume the first missing migration is safe to apply or that its effects are entirely absent.

Do not:
- blindly replay all 17 migrations;
- insert migration-ledger rows merely to make CLI push proceed;
- apply only the newest audio migration while its draft-table prerequisites are absent;
- infer that an object is fully deployed from a similarly named table or function alone.

## Required reconciliation procedure

For each of the 17 versions:

1. Read the exact SQL and record every affected table, column, constraint, index, function, trigger, policy, grant, Storage setting, cron job or Edge Function dependency.
2. Query the live production catalog read-only and compare each expected object definition, owner, ACL, RLS flag, policy expression, constraint and relevant data invariant.
3. Classify the migration as:
   - **fully represented**: every intended effect is present and equivalent;
   - **partially represented**: some effects are missing or differ;
   - **not represented**: effects are absent;
   - **superseded**: a later verified implementation replaces it;
   - **unsafe / unresolved**: intent or dependencies cannot be proven.
4. Only after review, prepare a narrowly scoped forward-only reconciliation script for missing effects. Never replay historical SQL merely because its version is absent.
5. Test each forward script against an isolated PostgreSQL/Supabase-compatible environment, including RLS, grants, rollback and concurrency where relevant.
6. Prepare a separate, explicitly approved production change plan. Any migration-ledger repair must be performed only after the corresponding live effects are verified, and must preserve the exact version/name mapping.
7. Re-query production schema and ledger read-only after the approved change, then run authenticated integration tests and device acceptance.

## Current disposition

- Production Supabase remains read-only.
- No production DDL/DML, migration application, ledger repair, Storage update, Edge Function deployment, payment or refund operation was performed.
- No paid Supabase development branch was created.
- Audio PR remains Draft / unmerged pending full code review, CI completion, and the broader migration-ledger reconciliation.
