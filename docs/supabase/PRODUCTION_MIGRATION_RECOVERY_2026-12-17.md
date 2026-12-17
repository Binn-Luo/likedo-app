# Production migration recovery record

Recovered on 2026-12-17 from the production project's read-only `supabase_migrations.schema_migrations` table.

- Source project: `fjrqkucfylfxmsyvvfvq`.
- Source columns: `version`, `name`, and `statements[1]`.
- Recovered entries: 35.
- Total recovered SQL payload: 72,564 characters.
- The SQL in each file is copied from the recorded statement; it was not executed during recovery.
- No production DDL, DML, migration application, Edge Function deployment, or payment operation was performed.

## Relationship to existing candidate migrations

The 35 files listed below restore the exact version/name records found in the production migration ledger. The 16 migration files that were already in the integration branch were left untouched. Their exact version/name pairs are not present in the production ledger, so they remain candidate migrations and must be reconciled individually; their presence in Git does not mean they are deployed to production.

## Bootstrap limitation

This restores the 35 migration records actually present in the production migration ledger. It does **not** yet prove that a clean database can be built from zero: the earliest recovered migrations alter existing `public` tables, and the original foundational `001_initial_schema.sql` is not present in the current repository migration directory or among these 35 ledger entries. The foundational schema must be recovered and reviewed separately before claiming clean-room reproducibility.

These are historical migrations already recorded as applied in production. Do not replay them against the existing production project. Validate them only in an isolated development database after the foundational schema is restored.

## Messaging read-receipt finding

The exact production SQL for `20261213153436_add_secure_group_messaging_and_read_receipts` defines `private.mark_conversation_read` by setting `messages.read_at = now()` for every unread message in the conversation where `sender_id <> auth.uid()`. The state is stored on the message row, not per member. In a group conversation, one member opening the chat therefore marks those messages read globally for every member. The migration does not add `conversation_members.last_read_at` or a per-user `message_reads` table. Group read receipts remain a schema-level correctness issue and must be redesigned and tested in an isolated database before being described as per-member receipts.

## Supabase advisor snapshot (2026-12-17)

- Security advisor: `public.moderation_review_queue` has RLS enabled and no policies. This is deny-by-default for client roles and may be intentional for a service-only queue; verify that any moderation admin workflow uses a trusted server-side path rather than adding a broad client policy.
- Security advisor: leaked-password protection is disabled. Enable it in Supabase Auth settings before public launch after validating the user-facing password flow.
- Performance advisor: 42 indexes were reported unused at the time of inspection. Do not drop them based only on this snapshot; low traffic or recently reset statistics can produce false candidates. Reassess after representative usage.
- These advisor checks were read-only. No Auth settings, RLS policies, indexes, or production schema were changed.

## Recovered files

- `supabase/migrations/20261212094144_harden_post_visibility_policies.sql`
- `supabase/migrations/20261212094204_optimize_rls_auth_uid_calls_part1.sql`
- `supabase/migrations/20261212094210_optimize_profile_rls_auth_uid_calls.sql`
- `supabase/migrations/20261212094245_remove_unneeded_public_table_privileges.sql`
- `supabase/migrations/20261212095947_harden_direct_conversation_functions.sql`
- `supabase/migrations/20261212100045_isolate_security_definer_helpers.sql`
- `supabase/migrations/20261212101942_add_missing_foreign_key_indexes.sql`
- `supabase/migrations/20261212101958_harden_auth_profile_trigger_search_path.sql`
- `supabase/migrations/20261213061037_allow_guest_read_public_post_comments.sql`
- `supabase/migrations/20261213061143_enable_realtime_notifications.sql`
- `supabase/migrations/20261213062428_restrict_avatar_bucket_object_listing.sql`
- `supabase/migrations/20261213062448_allow_text_posts.sql`
- `supabase/migrations/20261213063126_tighten_notification_follow_and_storage_permissions.sql`
- `supabase/migrations/20261213063216_add_post_media_library.sql`
- `supabase/migrations/20261213063315_generate_social_activity_notifications.sql`
- `supabase/migrations/20261213063342_protect_post_counters_and_comment_thread_integrity.sql`
- `supabase/migrations/20261213063459_add_public_profile_social_stats_rpc.sql`
- `supabase/migrations/20261213063543_isolate_profile_stats_privileged_function.sql`
- `supabase/migrations/20261213065104_add_content_reporting_and_moderation_foundation.sql`
- `supabase/migrations/20261213065334_allow_users_to_read_own_moderation_actions.sql`
- `supabase/migrations/20261213105543_harden_trigger_search_paths_and_moderation_fk_indexes.sql`
- `supabase/migrations/20261213153436_add_secure_group_messaging_and_read_receipts.sql`
- `supabase/migrations/20261213155932_commerce_catalog_cart_foundation.sql`
- `supabase/migrations/20261213160121_commerce_cart_guest_privilege_hardening.sql`
- `supabase/migrations/20261213160159_commerce_cart_stock_guard.sql`
- `supabase/migrations/20261213160302_commerce_orders_payment_ledger_foundation.sql`
- `supabase/migrations/20261213160309_commerce_order_rls_recursion_fix.sql`
- `supabase/migrations/20261213160411_commerce_catalog_rls_policy_consolidation.sql`
- `supabase/migrations/20261213161513_commerce_customer_addresses.sql`
- `supabase/migrations/20261213161547_commerce_default_address_rpc.sql`
- `supabase/migrations/20261214002347_commerce_after_sales_foundation.sql`
- `supabase/migrations/20261214002414_commerce_after_sales_open_request_guard.sql`
- `supabase/migrations/20261214002425_customer_refund_requests.sql`
- `supabase/migrations/20261214002707_commerce_after_sales_exact_amount_rpc.sql`
- `supabase/migrations/20261216052412_index_conversations_created_by.sql`
