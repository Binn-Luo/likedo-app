# LikeDo delivery status

**Audit date:** 2026-12-18 (UTC+8)  
**Repository:** `Binn-Luo/likedo-app`  
**Main branch at audit:** `fe89cddf4ba57cac32af2f69135b149b7003687f`  
**Delivery classification:** integrated release candidate, not production release.

## 1. Recent integration

| PR | Result | What changed | Validation boundary |
|---|---|---|---|
| #24 | Merged 2026-12-17 | Broad app integration: five-tab Flutter app, content, auth, messaging, shop, candidate backend and CI | Merge does not deploy candidate Supabase migrations/functions |
| #38 | Merged | Independent audio publishing and Home audio channel foundation | CI and isolated database checks; no production deployment |
| #39 | Merged | SKU-required checkout validation, stock locking, rollback and idempotency | Isolated PostgreSQL; no production migration |
| #40 | Merged | Concurrent checkout idempotency regression test | Isolated PostgreSQL; no production migration |
| #41 | Merged | Seller fulfillment transaction hardening and access checks | Isolated PostgreSQL; no production migration |
| #43 | Merged | Refund request ledger hardening, locking, idempotency and amount/status guards | Isolated PostgreSQL; does not call provider refund API |
| #44 | Merged 2026-12-18 | Protect payment states from delayed/out-of-order non-success webhooks | Flutter, Android/iOS simulator, isolated PostgreSQL and reconciliation CI passed; no production deployment |
| #42 | Merged 2026-12-18 | Explicitly reject NULL seller fulfillment actions; regression test ensures no shipment is created | GitHub checks passed; no production database write |

## 2. Verified CI evidence

PR #44 head `df0cfb5b3ab8c698513c2e28be11e9a6bc23c6cb` passed:

- Flutter Analyze and Flutter tests with coverage.
- Android Debug APK and Release APK builds; INTERNET permission assertion.
- Android emulator boot and app launch smoke test.
- iOS simulator build and app launch/screenshot step.
- Isolated PostgreSQL jobs for audio migration, checkout SKU validation and concurrent idempotency, seller fulfillment, payment webhook terminal-state protection, refund request guards, and production-schema reconciliation.

PR #42 head `2f753ea8b22135830256883dd6ee348143a81ddb` passed its Flutter/platform and isolated PostgreSQL checks.

**Interpretation:** this proves the tested commits passed the listed CI jobs. It does not prove a physical Android/iPhone acceptance test, production migration, deployed Edge Function, real payment capture, provider refund, or full marketplace launch readiness. Post-merge main-branch verification should be recorded separately when available.

## 3. Current app architecture snapshot

- Flutter app with GoRouter and a five-branch stateful shell: Home, Shorts, Create, Messages, Profile.
- Guest navigation is not globally blocked by an AuthGate. Account-required actions call a dismissible sign-in dialog.
- AuthService includes email/password sign-in, sign-up, password reset/update, sign-out and password-recovery routing.
- Main feature areas present in source: Home feed/search/post detail, Shorts, Create/drafts/collections/audio, Messages/notifications, Profile/settings, and Shop/cart/checkout/orders/addresses/seller workflows/after-sales.
- Home channels include All, Recommended, Following, Live, Audio, Nearby and Marketplace. Audio is independent content, not background music. Marketplace remains a Home channel and does not add a bottom tab.
- Tests exist for guest navigation, auth dialog, create drafts, media upload policy, feed models, messages models, shop/address/product models and currency formatting.

Source presence and unit tests do not establish that every workflow is complete end-to-end.

## 4. Commerce and production boundary

The repository contains candidate SQL migrations and Edge Function source for checkout, pricing, payment intents, Airwallex webhook handling, refunds and seller fulfillment. A committed migration/function is not evidence of production deployment.

Known release blockers that remain:

1. Production checkout must be reconciled against the candidate SKU and checkout guards, including the existing production function's `search_path`, ACL and variant-SKU behavior.
2. Candidate `payment-intent-create` and `airwallex-webhook` are not confirmed as deployed production functions.
3. Real provider eligibility, merchant onboarding, sandbox charge/refund, webhook signature verification, replay/idempotency, settlement and reconciliation have not been accepted end-to-end.
4. A refund request is not a provider refund. Provider refund execution and verified refund callbacks remain separate work.
5. Return shipping, receipt/inspection, inventory restock, multi-package fulfillment, delivery confirmation and carrier webhooks need complete state flows.
6. Final tax/shipping/duty calculation and country-specific currency/rounding rules need market-by-market validation.
7. Leaked Password Protection was previously identified as disabled in Supabase Auth Advisor and remains a configuration item to review. Do not change production Auth settings without explicit approval and impact review.

## 5. Content, social and platform acceptance still needed

- Guest vs signed-in access matrix across posts, comments, likes, follows, bookmarks, messages and private media.
- Email confirmation and deep-link callback on real Android/iOS devices; sign-out, session expiry and account switching.
- Home mixed feed paging, Nearby location permissions, search behavior, recommendation quality and media loading.
- Shorts playback lifecycle, current-page-only playback, buffering/recovery, preload and performance on physical devices.
- Create upload interruption/retry, image/video/audio format coverage, storage ownership and post-publish cleanup.
- Messages dual-account send/receive, realtime reconnect, unread/read positions, notifications and block/report.
- Profile privacy, edit/avatar upload, account deletion/export and logout discoverability.
- Moderation, reports/appeals, copyright/rights handling, minor safeguards and region-specific policy.
- Live streaming remains a planned capability until ingest, playback, moderation, realtime interaction and operational controls are implemented and tested.

## 6. Next batch priorities

1. Finish a repository-wide source audit of auth/guest policy, content/media lifecycle, messaging, profile and commerce. Convert findings into a consolidated issue list before making feature changes.
2. Reconcile all candidate Supabase migrations against production migration history and live schema/function/policy/grant state. Do not replay migration files blindly.
3. Build a complete isolated integration test matrix for anon, two unrelated users, creator, seller and service role.
4. Complete provider sandbox charge/refund and webhook tests before considering real payment.
5. Complete physical-device acceptance for the critical journeys.
6. Update this file after each meaningful batch, retaining separate statuses for code, CI, production deployment and device acceptance.

## 7. Safety boundary

Production Supabase remains read-only under the current authorization. No production DDL/DML, migrations, Edge Function deployment, Auth/RLS/Storage changes, real order, payment or refund operation is authorized by this audit. Any production change requires separate explicit approval for the exact operation.

## 8. Additional source-audit findings (2026-12-18)

These are code-level gaps found by reading the current Home, Profile, Messages and auth routes. They are not claims about production deployment.

- **Home category filters:** the category row is currently rendered as text only; items do not respond to taps or filter feed results. The captured production `posts` schema has no category column. A real category feature therefore needs a stable category key, a forward-only schema migration, Create-editor selection, feed query filtering and isolated database tests.
- **Nearby:** currently shows an explicit placeholder. Location permission, privacy disclosure, distance query and ranking are not implemented.
- **Live:** public live-post filtering and a Create entry point exist, but ingest, playback, realtime audience interaction, moderation and operations are not implemented. Do not advertise live publishing as ready.
- **All features:** the Profile shortcut currently routes to Settings. Settings currently contains language selection and sign-out, not the full service catalog. A dedicated all-features destination is still needed.
- **Profile media:** profile display-name and bio editing exist; avatar upload/change is not implemented in the current ProfileRepository.
- **Messages:** the nine category tabs and notification-kind mapper exist. Actual visibility in Live, Shop and Creator categories depends on corresponding server-side event generation. Per-member group read receipts are feature-gated until the candidate `last_read_at` migration is deliberately reconciled and deployed.
- **Authentication:** Android and iOS callback URL schemes are present in source, and the app uses PKCE. Supabase Auth redirect allowlist, email delivery, email verification and password recovery still require real-device acceptance. Source configuration alone does not prove the production redirect configuration is correct.

The above items should be handled as a small number of coherent feature batches, not as unrelated one-line patches.

- **Authentication methods:** the current sign-in dialog implements email/password registration, sign-in and password reset. Phone one-tap/OTP, third-party identity providers, username-based password login and real-name verification placement are not implemented yet.

- **Audio production gate:** a fresh read-only inspection of the live `public.posts` check constraint still shows no `audio` content type. Audio publishing code and its forward migration are in Git, but production audio publishing is not enabled until the schema migration is explicitly reconciled and approved.
