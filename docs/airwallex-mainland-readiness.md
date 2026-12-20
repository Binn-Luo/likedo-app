# Airwallex integration readiness (Mainland China operating entity)

Status: architecture decision recorded; provider onboarding and payment acceptance are not yet verified.

## Product decision

LikeDo's planned operating entity is a company registered in mainland China. Airwallex is the preferred candidate for cross-border payment infrastructure. This is not a statement that the entity is approved for Airwallex online payment acceptance, any specific payment method, or marketplace fund splitting.

Domestic RMB payment acceptance must remain a separate provider adapter until a suitably licensed mainland payment partner and its platform/marketplace capabilities are approved.

## Verified repository state

The repository currently contains:

- `supabase/functions/payment-intent-create`: authenticates the buyer and creates a provider-neutral local payment intent. It does not call Airwallex.
- `supabase/functions/payment-transaction-prepare`: authenticates the buyer and prepares/reuses the authoritative local payment transaction.
- `supabase/functions/airwallex-payment-intent-create`: authenticates the buyer, revalidates the local transaction and currency precision, creates or retrieves an Airwallex PaymentIntent using a stable request ID, persists the provider ID, and only then returns the temporary client secret. It defaults to the sandbox host and requires server-side Airwallex credentials.
- Flutter checkout integration: the official Airwallex `0.4.0` SDK is wired into the native checkout screen with Android/iOS return schemes. The feature remains disabled by default behind `AIRWALLEX_CHECKOUT_ENABLED` until the Edge Functions, secrets, webhook, and sandbox test are configured.
- `supabase/functions/airwallex-webhook`: validates the raw-body HMAC signature and timestamp. Verified PaymentIntent lifecycle events are applied through `apply_verified_payment_provider_event`; individual `payment_attempt.*` events and retry-related PaymentIntent events are recorded through the separate `apply_verified_payment_attempt_event` ledger path.
- `public.apply_verified_payment_provider_event`: finds an existing `payment_transactions` row by provider and provider payment ID, validates amount/currency, and applies an idempotent PaymentIntent-level event.
- `public.payment_attempts` and `public.apply_verified_payment_attempt_event`: record provider-specific attempts beneath one local payment transaction, share provider event ID idempotency with the PaymentIntent event ledger, retain sanitized failure details, and prevent stale provider timestamps from regressing the latest attempt. A failed attempt does not by itself mark the parent PaymentIntent transaction as terminally failed.
- `public.prepare_payment_transaction_for_intent`: atomically creates/reuses and links the local transaction before provider interaction.
- `public.link_payment_transaction_to_intent`: remains available as a separately guarded service-only linking operation.

### Blocking integration gaps

1. The server-side Airwallex PaymentIntent creation endpoint is implemented in the repository but has not been configured or deployed. Its sandbox behavior has not yet been exercised against an Airwallex account.
2. The Flutter checkout SDK is now integrated and calls the provider-neutral local payment-intent endpoint followed by the server-side Airwallex PaymentIntent endpoint, then presents the native one-off payment session. This code path has passed CI but remains feature-gated and has not been exercised against an Airwallex sandbox account.
3. The webhook ledger requires a matching `payment_transactions` row with `provider='airwallex'` and a non-null `provider_payment_id`. The new endpoint persists this reference before returning checkout credentials, but sandbox webhook delivery and reconciliation still need end-to-end validation.
4. The original `numeric(12,2)` issue has been addressed in the repository by the multi-currency precision change to `numeric(20,4)` with isolated PostgreSQL regression tests. The database migration still needs to be applied and verified in the intended Supabase environment.
5. Mainland-entity Airwallex online payment acceptance, permitted currencies/payment methods, connected-account model, and marketplace settlement permissions remain subject to written confirmation from Airwallex. Do not infer eligibility from the ability to open an account.

## Airwallex API integration contract

Use the official API from a server-side Edge Function only:

- Sandbox base URL: `https://api.sandbox.airwallex.com`
- Production base URL: `https://api.airwallex.com`
- Obtain a bearer token with `POST /api/v1/authentication/login`, using server-side `x-client-id` and `x-api-key` headers. Tokens are short-lived (30 minutes); reuse until expiry.
- Create a PaymentIntent with `POST /api/v1/pa/payment_intents/create`.
- Use the finalized server-side order amount and currency, a merchant order identifier, and a stable request ID for idempotency. Never accept the payable amount from the client.
- Return only the PaymentIntent client secret and the minimum client configuration required by the approved client integration. Never expose the Airwallex API key, Client ID, or bearer token to Flutter.
- The PaymentIntent client secret is temporary (60 minutes); expired checkout sessions must be recreated safely with a new local attempt and idempotency lifecycle.
- Treat verified webhooks, not client redirects or SDK callbacks, as the authority for marking an order paid.

## Required implementation sequence

1. Resolve currency storage precision across order headers, order lines, payment transactions, refunds, and any other persisted monetary values. Add isolated PostgreSQL regression tests for JPY (0 decimals), USD (2), and KWD (3).
2. Add a service-only, atomic RPC that prepares/reuses a local payment transaction and links it to the buyer-owned, finalized payment intent before provider interaction. Preserve the existing lock order (payment transaction, then payment intent) wherever both are locked.
3. Implemented in repository: an Airwallex server adapter with sandbox/production host allowlisting, scoped-key authentication, short-lived token reuse, API timeouts, stable request IDs, strict response validation, and redacted logs. It still requires sandbox credentials and account testing.
4. Implemented in repository: persist the provider PaymentIntent ID and local transaction linkage before exposing checkout credentials. A persistence failure returns a retryable error and reuses the same provider request ID; a dedicated reconciliation process and end-to-end failure testing remain outstanding.
5. Implemented in repository: documented PaymentIntent and PaymentAttempt webhook mapping with separate transaction-level and attempt-level state. Failed attempts remain retryable under the same PaymentIntent; unknown events may be acknowledged after signature verification but must not mutate payment/order state.
6. Implemented in repository: automated tests for signature verification, timestamp skew, malformed payloads, duplicate events, event ID/payload conflicts, amount/currency mismatch, delayed/out-of-order PaymentIntent and PaymentAttempt events, and late success after reservation expiry. End-to-end sandbox delivery and reconciliation remain outstanding.
7. Flutter checkout SDK integration is implemented in the repository and merged. Before enabling it, confirm merchant eligibility and supported methods, configure sandbox credentials and webhook secrets, deploy the required functions/migrations to an isolated test project, and complete end-to-end sandbox verification.
8. Keep domestic RMB payment as a separate adapter and do not route it through Airwallex unless the merchant account is explicitly approved for that method.

## Required server secrets (names are proposed, not configured)

- `AIRWALLEX_ENVIRONMENT` (`sandbox` or `production`; default must be sandbox)
- `AIRWALLEX_CLIENT_ID`
- `AIRWALLEX_API_KEY`
- `AIRWALLEX_WEBHOOK_SECRET`
- `AIRWALLEX_ACCOUNT_ID` when account scoping is required

Secrets must be set only in the appropriate Supabase Edge Function secret store after sandbox onboarding. Do not commit credentials to Git.

## Release gates

No production activation until all are true:

- Airwallex confirms the mainland legal entity's permitted acceptance methods, settlement currencies, account model, and marketplace/connected-account eligibility in writing.
- Domestic RMB provider and licensing/platform settlement scope are confirmed separately.
- Variable-minor-unit monetary persistence tests pass.
- Payment transaction preparation, provider creation, PaymentIntent and PaymentAttempt webhook reconciliation, refunds, and order-state transitions pass isolated sandbox and PostgreSQL tests.
- Security review confirms credentials remain server-only and client payment state cannot mark an order paid.

This document is a readiness record, not evidence that any provider credentials are configured, any API has been called, or any payment has been processed.
