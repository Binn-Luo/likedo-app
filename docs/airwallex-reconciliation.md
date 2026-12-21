# Airwallex reconciliation endpoint (read-only phase)

## Purpose

`airwallex-reconciliation` is a service-only, read-only operation that retrieves the authoritative Airwallex PaymentIntent and compares it with LikeDo's local payment ledger. It returns a fail-closed decision preview. It does not write payment, intent, order, refund, or audit rows.

The provider retrieval endpoint is `GET /api/v1/pa/payment_intents/{id}`. Airwallex documents the `id`, `amount`, `currency`, `status`, and `updated_at` fields on its retrieve response. The API key must have Payment Acceptance read permission.

## Request

```http
POST /functions/v1/airwallex-reconciliation
Authorization: Bearer <Supabase legacy service-role JWT>
Content-Type: application/json

{
  "payment_transaction_id": "<LikeDo payment transaction UUID>"
}
```

The caller supplies only the local transaction UUID. The endpoint loads the provider and PaymentIntent identifiers from the server-side database. It does not accept a provider ID, amount, currency, or status from the caller.

## Checks

1. Requires the exact configured Supabase service-role/secret bearer. Customer access tokens are not accepted.
2. Loads the local payment transaction and its linked PaymentIntent.
3. Verifies provider identity, PaymentIntent reference, order, customer, amount, and currency across both local records.
4. Retrieves the provider PaymentIntent using server-held Airwallex credentials.
5. Validates the returned provider resource ID, amount, currency, status, and update timestamp.
6. Reads the latest local provider event after the provider retrieval. If the provider snapshot predates the latest event, or the timestamp is missing/invalid, the policy returns a no-op.
7. Applies the pure fail-closed reconciliation policy and returns only a sanitized decision.

## Response semantics

A successful response includes `read_only: true` and `applied: false`. A decision of `apply` means the snapshot is eligible for a later audited database operation. It does not update the transaction, PaymentIntent, or order. A `review` result signals a mismatch or conflict; a `noop` result is intentionally non-mutating.

Provider timeouts, rate limits, and temporary failures return retryable errors. Unknown provider states remain no-op outcomes. No raw provider response, client secret, payment method, card data, or credential is returned or logged.

## Not included

- No database mutation or reconciliation audit write.
- No scheduled invocation or automatic retry queue.
- No order-paid transition.
- No refund, capture, payout, split settlement, or merchant onboarding.
- No production deployment or secret configuration.

The next implementation phase must add an idempotent, row-locked database RPC and sanitized audit ledger before any state can be applied. The endpoint remains un-deployed until its sandbox test plan is completed.


## Reconciliation endpoint modes

The service-role-only `airwallex-reconciliation` endpoint accepts a `mode` field:
- Omitted or `preview`: read-only provider retrieval and decision preview. No database writes.
- `apply`: explicitly requests the audited PostgreSQL RPC. The RPC re-locks the transaction, order and PaymentIntent, rechecks linkage and webhook freshness, applies only permitted forward-safe transitions, and records a sanitized idempotent audit decision.

The apply mode is not enabled for client or guest sessions. It requires the same service-role bearer as the endpoint and the service-role-only RPC grant. An apply request does not guarantee a state change: stale, unsupported, conflicting or mismatched snapshots are recorded as no-op/review decisions. This code path is not deployed by this pull request; production remains unchanged.
