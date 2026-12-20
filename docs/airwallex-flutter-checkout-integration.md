# Airwallex Flutter checkout integration

## Included

- Official `airwallex_payment_flutter: ^0.4.0` SDK.
- SDK initialization defaults to Airwallex demo/sandbox. A production SDK environment requires an explicit `AIRWALLEX_ENVIRONMENT=production` release define.
- Android uses `FlutterFragmentActivity`, as required by the official plugin.
- Android and iOS register the `airwallexcheckout` return scheme while preserving the existing Supabase authentication callback.
- Checkout obtains a local payment-intent ID and provider client secret from authenticated Edge Functions. The amount and currency are read from the server response, never supplied by the client.
- The SDK's native payment sheet is invoked with a one-off session. Client results are displayed as submitted/processing/cancelled states only; the app does not mark orders paid from a client callback.

## Feature gate

`AIRWALLEX_CHECKOUT_ENABLED` defaults to `false`. This is intentional: the server function has not been deployed and no Airwallex sandbox credentials have been configured. The checkout button remains disabled until the operator has:

1. Confirmed the Airwallex account's sandbox access and enabled payment methods.
2. Configured `AIRWALLEX_CLIENT_ID` and `AIRWALLEX_API_KEY` as Supabase Edge Function secrets, plus the required Supabase server secrets.
3. Deployed the required payment-intent migrations and the `payment-intent-create`, `payment-transaction-prepare`, and `airwallex-payment-intent-create` Edge Functions to a non-production test environment.
4. Configured and verified the Airwallex webhook endpoint and signature secret.
5. Completed a sandbox checkout and verified that only a signed, amount/currency-matching webhook changes the authoritative payment ledger.

Only after these steps should a sandbox build set:

```sh
--dart-define=AIRWALLEX_CHECKOUT_ENABLED=true
```

For production, use a separately reviewed release configuration and the approved Airwallex production environment. Do not place Airwallex API credentials in Flutter build defines or the mobile app.

## Current limitations

- Apple Pay and Google Pay are not enabled in the session yet; they require merchant-specific wallet configuration and approval.
- Merchant onboarding, split settlement, payout, refunds, and payment reconciliation remain separate workstreams.
- No Edge Function was deployed and no real or sandbox charge was initiated by this code change.

## Android build compatibility

The root Android Gradle configuration now enables `buildFeatures.resValues` for Android library modules, including the Airwallex Flutter plugin. This compatibility fix was merged into `main` in PR #83. The checkout integration must pass a fresh full CI run against that updated base before it is merged.
