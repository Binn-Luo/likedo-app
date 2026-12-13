# LikeDo Flutter 2.0

A clean Flutter client scaffold based on **LikeDo 总产品规划与开发主文档 v1.0**.

## Product decisions implemented in the foundation

- Five bottom destinations only: Home, Shorts, Create, Messages, Profile.
- Guest-first navigation; there is no global AuthGate.
- Authentication is a dismissible dialog with an explicit close button.
- Create tab remains accessible to guests; protected creation actions prompt for sign-in.
- Chinese and English string foundation.
- Supabase initialization uses compile-time URL + publishable key; never embed service-role keys.
- Home channel order follows the product document: All, Recommended, Following, Live, Nearby, Marketplace; cast/search/scan actions are present as UI entry points.
- Profile layout foundation includes four social counters, 8 shortcut slots, and bottom content tabs.

## Important status

This is a clean **foundation scaffold**, not a finished production app. Home data, media upload, full auth callback handling, messages, marketplace, payment, live streaming, creator earnings, moderation integrations, and operator console are still to be implemented and tested. Placeholder UI is intentionally labelled as such.

## Create native platform folders

Run from this directory on a machine with Flutter installed:

```bash
flutter create --platforms=android,ios --org com.example .
flutter pub get
```

Then configure Android/iOS deep links for `com.example.likedo://login-callback` and register the exact redirect URL in Supabase Auth settings.

## Configure Supabase

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_YOUR_KEY
```

Use only the Supabase publishable key in the app. Keep service-role keys exclusively in trusted server environments.

## Build

```bash
flutter analyze
flutter test
flutter build apk --debug \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_YOUR_KEY
```

## Architecture

`lib/app` owns app composition and five-branch navigation. `lib/core` owns configuration, auth, theme and localization. Each page lives in its own `lib/features/<feature>` module. Shared UI belongs in `lib/shared`. Backend schema changes must be additive migrations only after live schema/RLS/storage audit.
