# Payment transaction preparation endpoint

## Purpose

`payment-transaction-prepare` is the authenticated server entry point for the
service-role-only `prepare_payment_transaction_for_intent(uuid,text)` RPC.

It verifies the caller's Supabase session, checks that the payment intent belongs
to that caller, chooses the provider from trusted server configuration, and then
creates or reuses the local payment transaction idempotently.

## Configuration

Set the Edge Function secret `LIKEDO_PAYMENT_PROVIDER` only after the relevant
provider and payment methods have been approved for the LikeDo operating entity.
The client cannot choose or override this value.

If the secret is absent or invalid, the endpoint returns
`503 PAYMENT_PROVIDER_NOT_CONFIGURED` and does not create a transaction.

## Request

```http
POST /functions/v1/payment-transaction-prepare
Authorization: Bearer <user access token>
Content-Type: application/json

{
  "payment_intent_id": "<uuid>"
}
```

## Safety contract

- The payment intent must belong to the authenticated user.
- The database RPC revalidates order ownership, finalized pricing, exact amount
  and currency, active payment intent, and live inventory reservation.
- The database RPC is executable only by `service_role`.
- Repeated requests reuse the same local transaction.
- This endpoint does not call Airwallex or another provider, create a
  provider-side PaymentIntent, authorize funds, capture funds, or mark an order
  paid.
- The response remains `payment_ready: false` until provider API integration,
  account approval, client checkout, and webhook configuration are complete.

## Release gates

Before enabling this endpoint in a live environment:

1. Confirm in writing which payment methods and currencies the mainland China
   operating entity may accept through the selected provider.
2. Set `LIKEDO_PAYMENT_PROVIDER` to the approved provider identifier.
3. Confirm the preparation migration is applied to the intended Supabase
   environment.
4. Add provider-side PaymentIntent creation with server-held credentials and
   idempotency, then connect the client checkout flow.
5. Configure and test signed webhooks, refunds, reconciliation, and settlement.

No production Supabase configuration or deployment is performed by this change.
