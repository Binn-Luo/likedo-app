# Airwallex payment reconciliation

## Purpose and safety boundary

The `airwallex-reconciliation` Edge Function is a service-only recovery path for comparing a LikeDo payment transaction with the authoritative Airwallex PaymentIntent. It supports two explicit modes:

- `preview` (the default): retrieves provider state and returns a sanitized decision. It performs no database writes.
- `apply`: requests the audited, row-locked PostgreSQL reconciliation RPC. The database rechecks all critical local links, amount, currency, snapshot freshness and state transitions before changing any payment or order state.

The endpoint is not a client checkout API. A customer access token or guest session cannot invoke it. Callers supply only a LikeDo `payment_transaction_id`; provider IDs, amounts, currencies and statuses are loaded from trusted server-side records or the provider.

## Provider retrieval and credentials

The endpoint retrieves `GET /api/v1/pa/payment_intents/{id}` using server-held Airwallex credentials. The API key needs Payment Acceptance read permission. Configure the Airwallex environment and credentials only in the server-side Edge Function secret store. Do not put them in Flutter, mobile build arguments, source control or client-visible responses.

The endpoint defaults to the Airwallex sandbox unless `AIRWALLEX_ENVIRONMENT=production` is explicitly configured. This repository change does not configure credentials or deploy the function.

## Request

```http
POST /functions/v1/airwallex-reconciliation
Authorization: Bearer <configured service-role bearer>
Content-Type: application/json

{
  "payment_transaction_id": "<LikeDo payment transaction UUID>",
  "mode": "preview"
}
```

Omit `mode` or set it to `preview` for read-only inspection. Set `mode` to `apply` only from a trusted server-side operator or controlled job. Never expose the service-role bearer to a mobile client or browser.

## Reconciliation checks

1. Authenticate the exact configured service-role bearer.
2. Load the local payment transaction and linked PaymentIntent.
3. Verify provider identity, provider PaymentIntent reference, order, customer, amount and currency.
4. Do not require the local PaymentIntent status to equal the local transaction status. A disagreement between those status fields is a ledger-drift condition that reconciliation must inspect, not an automatic rejection.
5. Retrieve the authoritative provider PaymentIntent and verify its resource ID.
6. Compare provider status, amount, currency and update timestamp against the local transaction.
7. Compare provider snapshot freshness with the latest locally received provider event.
8. In `apply` mode, invoke the service-role-only PostgreSQL RPC. The RPC takes row locks in transaction → order → PaymentIntent order and repeats the critical linkage, amount, currency and freshness checks under those locks.
9. Record a sanitized, idempotent audit decision. Only permitted forward-safe state transitions can be applied. Conflicts and mismatches are retained as review/no-op decisions rather than silently forcing an order paid.

## Response semantics

A preview response has `read_only: true` and `applied: false`. It includes both local status fields so an operator can identify local ledger drift.

An apply response has `read_only: false`, an `applied` boolean, a sanitized decision/reason, and an audit identifier. An apply request does not guarantee a state change. Duplicate snapshots return the prior audit decision. Unsupported states, stale snapshots, amount/currency mismatches and terminal conflicts do not become successful payments.

Provider timeouts, rate limits and temporary failures return retryable errors. Unknown provider states remain no-op outcomes. Raw provider payloads, client secrets, payment methods, card data and credentials are not returned or written to the reconciliation audit ledger.

## Operational status

Implemented in the repository:
- Read-only preview mode and explicit apply mode.
- Server-side Airwallex PaymentIntent retrieval.
- Row-locked PostgreSQL apply RPC.
- Sanitized audit ledger and snapshot-fingerprint idempotency.
- PostgreSQL and Deno validation, plus Flutter, Android and iOS CI checks.

Not yet performed:
- Supabase production migration application.
- Edge Function deployment or secret configuration.
- Airwallex sandbox credential setup and end-to-end sandbox verification.
- Scheduled invocation or automatic retry queue.
- Production activation, live payment, refund, payout, split settlement or merchant onboarding.

Keep checkout feature-gated off until the sandbox runbook has been completed and the merchant/legal/payment configuration has been separately approved.