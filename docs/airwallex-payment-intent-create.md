# Airwallex PaymentIntent creation endpoint

## Purpose

`airwallex-payment-intent-create` is the server-side bridge between LikeDo's
authoritative local payment ledger and Airwallex's PaymentIntent API. It accepts
only a LikeDo payment-intent ID. The payable amount, currency, order reference,
provider selection, and local transaction are all loaded or derived on the
server.

## Request

```http
POST /functions/v1/airwallex-payment-intent-create
Authorization: Bearer <Supabase user access token>
Content-Type: application/json

{
  "payment_intent_id": "<LikeDo payment intent UUID>"
}
```

## Server configuration

Required Edge Function secrets:

- `AIRWALLEX_CLIENT_ID`
- `AIRWALLEX_API_KEY`
- Supabase URL and service-role/secret key, plus publishable/anon key.

Optional:

- `AIRWALLEX_ENVIRONMENT`: `sandbox` (default) or `production`. The host is
  selected from a fixed allowlist; arbitrary URLs are not accepted.
- `AIRWALLEX_ACCOUNT_ID`: sent as `x-login-as` only when the scoped key needs
  an explicit account context.

Airwallex credentials must be scoped to the minimum required Payment Acceptance
permissions and must remain in the Edge Function secret store. Never add them
to Flutter, repository files, build arguments, or logs.

## Processing guarantees

1. Verifies the Supabase access token and payment-intent ownership.
2. Calls the service-role-only transaction preparation RPC, which rechecks the
   finalized order amount, currency, active payment intent, and live stock
   reservation.
3. Confirms the local transaction and order references match the intent.
4. Reads the active currency minor-unit metadata and rejects amounts that do
   not fit that currency's configured precision.
5. Obtains/reuses a short-lived Airwallex access token and creates the provider
   PaymentIntent with a stable request ID derived from the local transaction.
6. Validates the provider response ID, amount, and currency.
7. Persists the provider PaymentIntent ID to the local transaction and intent
   before returning the temporary client secret.

If a provider PaymentIntent is already recorded locally, the endpoint retrieves
that same resource instead of creating another one. If Airwallex creates the
resource but local persistence fails, the endpoint returns
`503 PROVIDER_PAYMENT_CREATED_PERSISTENCE_PENDING`. A retry uses the same
provider request ID, allowing reconciliation without intentionally creating a
second payment.

The response contains the temporary `client_secret` for the approved client
checkout integration. It never returns the Airwallex API key, Client ID, or
server bearer token. The client secret is not stored in the database.

## Response

A successful provider setup returns `payment_ready: true`, the provider
PaymentIntent ID, temporary client secret, exact amount/currency, and local
payment transaction ID. This means the provider-side PaymentIntent exists; it
does **not** mean the customer has paid. Only a verified webhook may advance
the authoritative payment ledger to a successful state.

## Not included

- No Flutter Airwallex SDK or hosted-checkout UI is wired by this endpoint.
- No capture, refund, payout, split settlement, or merchant onboarding is
  performed.
- No Supabase production deployment or secret configuration is performed.
- Production use remains blocked until Airwallex confirms the mainland
  operating entity's permitted payment methods, currencies, and marketplace
  capabilities in writing, and the complete sandbox/webhook/reconciliation
  test plan has passed.
