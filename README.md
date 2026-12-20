# LikeDo

LikeDo is a Flutter + Supabase global social-content and marketplace app.

## Product baseline

The confirmed product decisions and scope are maintained in the single product document:

- [LikeDo product and development baseline](LikeDo_总产品规划与开发主文档_v1.0.md)
- Five bottom destinations: Home, Shorts, Create, Messages, Profile.
- Home channels: All, Recommended, Following, Live, Nearby, Marketplace.
- Guest browsing is allowed. Sign-in is requested only for account-protected actions through a dismissible authentication dialog.
- Launch languages: Simplified Chinese and English.
- Marketplace and payment are in the first-launch scope; real payment activation remains blocked on provider eligibility, integration, sandbox verification and release approval.
- Regional age protections and compliance rules must be implemented for each launch market.

## Repository structure

- `lib/app`: app composition, router and five-tab shell.
- `lib/core`: authentication, configuration, localization and theme.
- `lib/features`: auth, home, shorts, create, messages, profile, settings and shop.
- `lib/shared`: shared UI and utilities.
- `supabase/migrations`: candidate database migrations. A migration file in Git does **not** mean it has been applied to production.
- `supabase/functions`: Edge Function source. A source file in Git does **not** mean it has been deployed.
- `test/`: Flutter unit and widget tests.
- `docs/ARCHITECTURE_AUDIT_2026-12-16.md`: current architecture, production/backend and delivery audit.
- `LikeDo_开发进度.md`: detailed implementation and verification history.

## Current delivery status

This repository contains an integrated **release candidate**, not a released production app.

- PR #24 was merged on 2026-12-17. It is closed and must not be treated as an open integration PR.
- CI is commit-specific. At the time of this update, Flutter CI run #1173 for the integration branch head has completed dependency installation and Flutter Analyze; tests with coverage are still running, and Android build steps have not started. Check the linked GitHub Actions run for the current result rather than relying on older run numbers.
- The repository is an integrated release candidate, not a production release. Physical-device acceptance remains outstanding.
- Production Supabase has been inspected read-only. Candidate migrations and candidate Edge Function changes have not been deployed unless explicitly recorded as production versions.
- The current Home feed excludes product content; the Home Shop channel opens the independent `/shop` catalog. Live payment collection, provider refunds, complete return logistics and delivery confirmation are not yet production-ready.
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
6. PR #24 is already merged. Do not recreate or re-merge it; require separate release approval after current CI, security review and device acceptance.
