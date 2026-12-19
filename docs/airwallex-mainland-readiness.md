# Airwallex integration readiness (Mainland China operating entity)

Status: architecture decision recorded; provider onboarding and payment acceptance are not yet verified.

## Product decision

LikeDo's planned operating entity is a company registered in mainland China. Airwallex is the preferred candidate for cross-border payment infrastructure. This is not a statement that the entity is approved for Airwallex online payment acceptance, any specific payment method, or marketplace fund splitting.

Domestic RMB payment acceptance must remain a separate provider adapter until a suitably licensed mainland payment partner and its platform/marketplace capabilities are approved.

## Verified repository state

The repository currently contains:

- `supabase/functions/payment-intent-create`: authenticates the buyer and creates a provider-neutral local payment intent. It currently returns HTTP 202 with `payment_ready: false` and `PAYMENT_PROVIDER_NOT_CONFIGURED`. It does not call Airwallex.
- `supabase/functions/airwallex-webhook`: validates the raw-body HMAC signature and timestamp, then calls `apply_verified_payment_provider_event`.
- `public.apply_verified_payment_provider_event`: finds an existing `payment_transactions` row by provider and provider payment ID, validates amount/currency, and applies an idempotent event.
- `public.link_payment_transaction_to_intent`: links an existing payment transaction to a local payment intent after checking buyer, order, amount, currency, and provider.

### Blocking integration gaps

1. The current `payment-intent-create` function does not create an Airwallex PaymentIntent, persist its provider ID, or link a payment transaction.
2. The webhook ledger requires a matching `payment_transactions` row with `provider='airwallex'` and a non-null `provider_payment_id`. Without a pre-created and linked transaction, a valid Airwallex webhook cannot be applied.
3. The original commerce ledger defines `orders`, `order_items`, `payment_transactions`, and `refund_records` monetary columns as `numeric(12,2)`. That precision cannot faithfully represent currencies with zero or three minor-unit digits. Currency metadata and quote calculations support variable minor units, so the persisted order/payment ledger precision must be reconciled before multi-currency payments are enabled.
4. Mainland-entity Airwallex online payment acceptance, permitted currencies/payment methods, connected-account model, and marketplace settlement permissions remain subject to written confirmation from Airwallex. Do not infer eligibility from the ability to open an account.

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
3. Implement an Airwallex server adapter with sandbox/production host allowlisting, scoped-key authentication, token expiry handling, API timeouts, idempotent create calls, strict response validation, and redacted logs.
4. Persist the provider PaymentIntent ID and transaction linkage before exposing checkout credentials to the client. Add reconciliation handling for provider success followed by local persistence failure.
5. Expand webhook mapping only for documented events and map statuses conservatively. Unknown events may be acknowledged after signature verification but must not mutate payment/order state.
6. Add automated tests for signature verification, timestamp skew, malformed payloads, duplicate events, event ID/payload conflicts, wrong account, amount/currency mismatch, delayed/out-of-order events, and late success after reservation expiry.
7. Add the Flutter checkout integration only after the approved Airwallex client SDK/hosted flow and merchant eligibility are confirmed.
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
- Payment transaction preparation, provider creation, webhook reconciliation, refunds, and order-state transitions pass isolated sandbox and PostgreSQL tests.
- Security review confirms credentials remain server-only and client payment state cannot mark an order paid.

This document is a readiness record, not evidence that any provider credentials are configured, any API has been called, or any payment has been processed.
