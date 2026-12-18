# LikeDo

LikeDo is a Flutter + Supabase global social-content and marketplace app.

## Product baseline

The confirmed product decisions and scope are maintained in the [LikeDo product and development baseline](LikeDo_总产品规划与开发主文档_v1.0.md), with the latest delivery evidence in [Delivery status (2026-12-18)](docs/DELIVERY_STATUS_2026-12-18.md).

- Five bottom destinations: Home, Shorts, Create, Messages, Profile.
- Home channels: All, Recommended, Following, Live, Audio, Nearby, Marketplace. Audio is an independent content channel, not background music.
- Guest browsing is allowed across the five main destinations. Sign-in is requested only for account-protected actions through a dismissible authentication dialog.
- Launch languages: Simplified Chinese and English.
- Marketplace and payment are in the first-launch scope; real payment activation remains blocked on provider eligibility, production-safe integration, sandbox verification and release approval.
- Regional age protections and compliance rules must be implemented for each launch market.

## Repository structure

- `lib/app`: app composition, router and five-tab shell.
- `lib/core`: authentication, configuration, localization and theme.
- `lib/features`: auth, home, shorts, create, messages, profile, settings and shop.
- `lib/shared`: shared UI and utilities.
- `supabase/migrations`: candidate database migrations. A migration file in Git does **not** mean it has been applied to production.
- `supabase/functions`: Edge Function source. A source file in Git does **not** mean it has been deployed.
- `test/`: Flutter unit and widget tests.
- `docs/ARCHITECTURE_AUDIT_2026-12-16.md`: historical first-stage architecture and production/backend audit; read it with the newer delivery status.
- `LikeDo_开发进度.md`: detailed implementation and verification history. Older dated entries are historical, not current status.

## Current delivery status

This repository contains an integrated **release candidate**, not a released production app.

- PR #24 was merged into `main` on 2026-12-17; it is not an open draft.
- PR #42 (reject NULL seller fulfillment actions), PR #44 (prevent out-of-order payment webhook state regressions), PR #45 (documentation sync), PR #46 (navigation/Profile UI alignment), PR #47 (Profile service hub and avatar upload), PR #48 (Home category filtering), and PR #49 (privacy-preserving Nearby discovery) were merged on 2026-12-18.
- PR #49 passed Flutter Analyze/tests, Android Debug/Release APK builds, Android emulator launch smoke, iOS simulator build/launch, and isolated PostgreSQL privacy/radius checks. Its candidate Nearby migration remains undeployed. Earlier PRs also passed their respective isolated PostgreSQL and platform CI checks.
- These are GitHub-hosted CI and disposable-database results. They do not prove physical-device acceptance or production backend deployment.
- Production Supabase remains under read-only review. Candidate migrations and candidate Edge Function changes are not production deployments unless separately verified and recorded.
- Home feed product cards are excluded; the Home Marketplace channel opens the independent `/shop` catalog. Home category filtering and Nearby discovery are implemented in code, but their candidate migrations are not deployed. Live payment collection, provider refunds, complete return logistics and delivery confirmation are not yet production-ready.
- No production database writes, real orders, payment captures, refunds or function deployments are performed as part of routine repository review.

## Local development

Install the Flutter SDK and platform toolchains for your workstation, then run:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Supply Supabase URL and publishable key through the supported build-time configuration. Never put a Supabase service-role / secret key in the client app.

## Engineering rules

1. Do not delete or recreate production data, tables, policies or functions to clean up client code.
2. Review schema, grants, RLS, triggers, function permissions and Storage policies before proposing database changes.
3. Keep production changes separate from candidate migrations and require explicit release approval.
4. Validate guest, authenticated-user and seller access separately.
5. Do not label a feature complete based only on UI code or a committed source file. Record CI, integration, backend deployment and device-acceptance evidence separately.
6. Keep historical audit notes clearly dated; do not let old PR or CI status masquerade as current state.
