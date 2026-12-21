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
- PostgreSQL and Deno validation, plus Flutter, Android and iOS CI checks.\n- A service-only reconciliation queue with ledger-drift discovery, bounded retries, lease recovery, dead-letter handling and manual-review routing.\n- A guarded Edge Function worker that previews first and applies only an eligible forward-safe decision.

Not yet performed:
- Supabase production migration application.
- Edge Function deployment or secret configuration.
- Airwallex sandbox credential setup and end-to-end sandbox verification.
- Sandbox scheduler configuration, Vault secret provisioning and scheduled worker activation.
- Production activation, live payment, refund, payout, split settlement or merchant onboarding.

Keep checkout feature-gated off until the sandbox runbook has been completed and the merchant/legal/payment configuration has been separately approved.

## Operator recovery procedure

Use this procedure only after the Edge Function has been deployed to a non-production Supabase environment and its server-side Airwallex sandbox credentials have been configured by an authorized operator. The current repository state alone is not an operational deployment.

1. Identify the LikeDo `payment_transaction_id` from an authorized internal order/payment support record. Do not accept a provider ID, amount, currency or status copied from a customer message as reconciliation input.
2. Confirm that the order and payment belong to the expected customer in the internal support system. If ownership is uncertain, stop and escalate.
3. Call the service-only endpoint with `mode: "preview"`. Preview is read-only. Record the returned decision, local transaction status, local PaymentIntent status, provider status and provider update time in the support case. Do not copy bearer tokens or provider credentials into the case.
4. If the decision is a no-op, stale snapshot, unsupported status, missing reference, amount/currency mismatch or terminal conflict, do not retry with modified values. Escalate for investigation and preserve the audit/support evidence.
5. If the preview indicates a permitted forward-safe reconciliation, independently verify the order/payment linkage and expected amount/currency. Only then may an authorized server-side operator submit `mode: "apply"`. Never invoke apply from Flutter, a browser, a customer session or a client redirect.
6. Confirm the apply response and audit identifier. If the request times out or returns a retryable error, do not assume it failed or succeeded. Re-run preview first. A repeated apply is protected by the snapshot fingerprint and database idempotency, but the operator must still inspect the latest decision before retrying.
7. Verify the resulting payment and order state through the authorized internal support view and the reconciliation audit record. Do not manually edit payment/order rows or mark an order paid with ad hoc SQL.
8. Close the support case only after the state and audit record agree. Otherwise leave it open and escalate.

### Decision handling

| Outcome | Operator action |
| --- | --- |
| Applied or duplicate snapshot | Verify resulting state and audit identifier; do not create another payment action. |
| Stale snapshot | Run preview again after the latest verified provider event is available. |
| Temporary provider/API failure | Wait for provider availability, then preview again. No automatic retry worker is currently deployed. |
| Missing provider reference or unsupported provider status | Stop and escalate; do not guess or fill in provider fields. |
| Amount, currency, ownership or resource-ID mismatch | Stop immediately and escalate as a payment integrity issue. |
| Terminal-state conflict or review/no-op decision | Preserve evidence and require manual investigation; never force a paid state. |

## Sandbox verification checklist

After deployment to an isolated sandbox project, an authorized operator should complete and record all of the following before considering checkout activation:

- Configure sandbox-only Airwallex credentials and webhook secret in the Supabase Edge Function secret store.
- Apply the reviewed migration to the isolated sandbox database and deploy the reviewed Edge Function. Do not use production credentials.
- Confirm that a customer token and an unauthenticated request are rejected by the reconciliation endpoint.
- Confirm that preview retrieves the matching sandbox PaymentIntent and makes no database changes.
- Exercise a local PaymentIntent/transaction status mismatch and verify preview reports both local status values without rejecting solely for that mismatch.
- Exercise amount, currency, provider-reference, order/customer ownership and stale-snapshot mismatches; each must fail closed without changing order/payment state.
- Exercise an eligible forward-safe sandbox state in apply mode and verify the audit record, row-locked state change and duplicate-fingerprint behavior.
- Exercise provider timeout/rate-limit and unknown-status outcomes; confirm they remain retryable or no-op and never mark an order paid.
- Verify webhook delivery and reconciliation freshness handling together, including a newer verified webhook arriving around the provider GET.
- Save sanitized request/response evidence and CI run references. Never save credentials, client secrets, card data or full sensitive provider payloads.

The checklist is not complete until each result is recorded. Passing repository CI is not a substitute for sandbox end-to-end verification.

## Scheduling and retry ownership

The repository now contains a bounded queue and a guarded worker, but neither is deployed or scheduled. The worker is disabled unless the server-side Edge Function secret `AIRWALLEX_RECONCILIATION_WORKER_ENABLED=true` is explicitly set.

The worker performs a bounded candidate scan before claiming jobs. It discovers:
- A missing linked PaymentIntent reference.
- A mismatch between local PaymentIntent and payment transaction status.
- A payment that remains in `created`, `requires_action` or `processing` for at least five minutes.

The queue uses one active job per transaction, row-locked `SKIP LOCKED` claims, a 180-second worker lease, a maximum of eight attempts, exponential backoff beginning at 30 seconds and capped at one hour, and a dead-letter state after the retry limit. A worker lease that expires after a crash is made retryable. Unsupported provider states and integrity conflicts go to `needs_review`, not an endless retry loop.

For each claimed transaction, the worker:
1. Calls the service-only reconciliation endpoint in `preview` mode.
2. Calls `apply` only when preview explicitly returns an eligible `apply` decision.
3. Retries stale snapshots and transient API/network failures with bounded backoff.
4. Routes unknown states, mismatches and terminal conflicts to manual review.
5. Stores only sanitized reason codes and job lifecycle events.

### Sandbox activation runbook

Do not activate the worker in production as part of this repository change. In an isolated sandbox project, an authorized operator must:

1. Apply the reviewed reconciliation and queue migrations.
2. Deploy both `airwallex-reconciliation` and `airwallex-reconciliation-worker` Edge Functions.
3. Configure sandbox-only Airwallex credentials and the Supabase service-role bearer in server-side Edge Function secrets. Keep `AIRWALLEX_ENVIRONMENT=sandbox`.
4. Keep `AIRWALLEX_RECONCILIATION_WORKER_ENABLED=false` until manual preview/apply tests pass.
5. Store two additional secrets in Supabase Vault using the Dashboard's Vault interface: `likedo_supabase_url` and `likedo_reconciliation_worker_bearer`. The latter must match the service-role bearer configured for the Edge Functions. Do not paste secrets into source control, mobile settings, SQL migration files or workflow logs.
6. Confirm that the `pg_cron`, `pg_net` and `vault` extensions are available in the sandbox database. If any are unavailable, do not schedule the worker.
7. After manual sandbox tests pass, set `AIRWALLEX_RECONCILIATION_WORKER_ENABLED=true` in the sandbox Edge Function secrets.
8. Schedule the worker using the following SQL only in the isolated sandbox database, after confirming the Vault secret names and extension availability:

```sql
select cron.schedule(
  'likedo-airwallex-reconciliation-worker',
  '* * * * *',
  $job$
  select net.http_post(
    url := (
      select decrypted_secret
      from vault.decrypted_secrets
      where name = 'likedo_supabase_url'
      limit 1
    ) || '/functions/v1/airwallex-reconciliation-worker',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'likedo_reconciliation_worker_bearer'
        limit 1
      )
    ),
    body := '{"limit":10}'::jsonb
  );
  $job$
);
```

9. Verify the scheduled run, queue outcomes, audit ledger and sanitized worker response. Confirm that no credentials or provider payloads appear in logs.
10. Exercise retry, lease expiry, dead-letter and manual-review cases before considering the worker operational.

The SQL above is a runbook example only. It is not executed by the migration or GitHub Actions. No cron job, Vault secret, Edge Function deployment or Supabase database change is created by this pull request.

Until sandbox verification and a separate activation approval:
- Reconciliation remains manually initiated.
- The worker remains disabled.
- Checkout remains feature-gated off.
- No live payment, refund, payout, split settlement or merchant onboarding is permitted.
