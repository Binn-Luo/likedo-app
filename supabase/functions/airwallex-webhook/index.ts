import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { verifyWebhookSignature } from "./security.ts";
import { parseRefundWebhookEvent } from "./refund_webhook.ts";
import { paymentStatusForEvent } from "./event_status.ts";
import {
  normalizeFailureCode,
  paymentAttemptStatusForEvent,
} from "./attempt_status.ts";

const PROVIDER = "airwallex";
const MAX_BODY_BYTES = 256 * 1024;

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function bytesToHex(bytes: ArrayBuffer): string {
  return Array.from(new Uint8Array(bytes))
    .map((value) => value.toString(16).padStart(2, "0"))
    .join("");
}

function parseOccurredAt(value: unknown): string | null {
  if (typeof value !== "string" || value.length > 80) return null;
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? null : date.toISOString();
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);

  const secret = Deno.env.get("AIRWALLEX_WEBHOOK_SECRET");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey =
    Deno.env.get("SUPABASE_SECRET_KEY") ??
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!secret || !supabaseUrl || !serviceRoleKey) {
    console.error("Airwallex webhook endpoint is missing server configuration.");
    return json({ error: "SERVER_CONFIGURATION_ERROR" }, 500);
  }

  const contentLength = Number(req.headers.get("content-length") ?? "0");
  if (contentLength > MAX_BODY_BYTES) return json({ error: "PAYLOAD_TOO_LARGE" }, 413);

  const rawBody = await req.text();
  if (new TextEncoder().encode(rawBody).byteLength > MAX_BODY_BYTES) {
    return json({ error: "PAYLOAD_TOO_LARGE" }, 413);
  }

  const timestamp = req.headers.get("x-timestamp") ?? "";
  const signature = req.headers.get("x-signature") ?? "";
  let verified = false;
  try {
    verified = await verifyWebhookSignature(timestamp, rawBody, signature, secret);
  } catch (error) {
    console.error("Airwallex signature verification failed internally:", error);
    return json({ error: "SIGNATURE_VERIFICATION_FAILED" }, 401);
  }
  if (!verified) return json({ error: "INVALID_WEBHOOK_SIGNATURE" }, 401);

  let event: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(rawBody);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return json({ error: "INVALID_EVENT_PAYLOAD" }, 400);
    }
    event = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "INVALID_EVENT_PAYLOAD" }, 400);
  }

  const expectedAccountId = Deno.env.get("AIRWALLEX_ACCOUNT_ID");
  const receivedAccountId = typeof event.account_id === "string"
    ? event.account_id
    : typeof event.accountId === "string"
    ? event.accountId
    : "";
  if (expectedAccountId && receivedAccountId !== expectedAccountId) {
    console.error("Airwallex webhook account does not match the configured account.");
    return json({ error: "WEBHOOK_ACCOUNT_MISMATCH" }, 403);
  }

  const eventId = typeof event.id === "string" ? event.id : "";
  const eventName = typeof event.name === "string" ? event.name : "";
  const data = event.data && typeof event.data === "object"
    ? event.data as Record<string, unknown>
    : null;
  const object = data?.object && typeof data.object === "object"
    ? data.object as Record<string, unknown>
    : null;

  if (!eventId || eventId.length > 255 || !eventName || eventName.length > 120 || !object) {
    return json({ error: "INVALID_EVENT_IDENTITY" }, 400);
  }

  const payloadHash = bytesToHex(await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(rawBody),
  ));
  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Refund state updates require an explicitly pinned Airwallex account.
  // This only records verified provider outcomes; it never initiates a refund.
  if (eventName.startsWith("refund.")) {
    if (!expectedAccountId) {
      console.error("Airwallex refund webhook requires AIRWALLEX_ACCOUNT_ID.");
      return json({ error: "REFUND_WEBHOOK_ACCOUNT_NOT_CONFIGURED" }, 500);
    }
    if (!receivedAccountId || receivedAccountId !== expectedAccountId) {
      return json({ error: "WEBHOOK_ACCOUNT_MISMATCH" }, 403);
    }

    const parsedRefund = parseRefundWebhookEvent(event);
    if (!parsedRefund.ok) {
      return json({ error: parsedRefund.reason }, 400);
    }

    const refund = parsedRefund.value;
    const { data: result, error } = await admin.rpc(
      "apply_verified_refund_provider_event",
      {
        p_provider: PROVIDER,
        p_provider_event_id: refund.eventId,
        p_provider_refund_id: refund.refundId,
        p_provider_payment_id: refund.paymentIntentId,
        p_event_type: refund.eventName,
        p_provider_status: refund.providerStatus,
        p_amount: refund.amount,
        p_currency: refund.currency,
        p_payload_sha256: payloadHash,
        p_provider_occurred_at: refund.occurredAt,
      },
    );

    if (error) {
      console.error("Verified Airwallex refund event could not be applied:", error.message);
      return json({ error: "REFUND_EVENT_APPLY_FAILED" }, 500);
    }
    return json({ received: true, processed: true, scope: "refund", result });
  }

  // PaymentAttempt events are persisted separately from the parent PaymentIntent.
  // The PaymentIntent transaction remains the authoritative source for order payment.
  const isAttemptEvent = eventName.startsWith("payment_attempt.");
  const isRetryLifecycleEvent =
    eventName === "payment_intent.payment_failed" ||
    eventName === "payment_intent.requires_payment_method";

  if (isAttemptEvent || isRetryLifecycleEvent) {
    const latestAttempt = isRetryLifecycleEvent &&
        object.latest_payment_attempt &&
        typeof object.latest_payment_attempt === "object"
      ? object.latest_payment_attempt as Record<string, unknown>
      : object;

    const attemptId = typeof latestAttempt.id === "string" ? latestAttempt.id : "";
    const paymentIntentId = isAttemptEvent
      ? (typeof object.payment_intent_id === "string" ? object.payment_intent_id : "")
      : (typeof object.id === "string" ? object.id : "");
    if (!attemptId || !paymentIntentId) {
      return json({
        received: true,
        processed: false,
        reason: "PAYMENT_ATTEMPT_REFERENCE_MISSING",
      });
    }

    const failureDetails = latestAttempt.failure_details &&
        typeof latestAttempt.failure_details === "object"
      ? latestAttempt.failure_details as Record<string, unknown>
      : null;
    const rawFailureCode = latestAttempt.failure_code ?? failureDetails?.code;
    const failureCode = normalizeFailureCode(rawFailureCode);
    const attemptStatus = paymentAttemptStatusForEvent(
      eventName,
      latestAttempt.status,
      failureCode,
    );
    if (!attemptStatus) {
      return json({ received: true, processed: false, reason: "ATTEMPT_EVENT_NOT_MAPPED" });
    }

    const amountValue = typeof latestAttempt.amount === "number"
      ? latestAttempt.amount
      : object.amount;
    const currencyValue = typeof latestAttempt.currency === "string"
      ? latestAttempt.currency
      : object.currency;
    const amount = typeof amountValue === "number" ? amountValue : Number.NaN;
    const currency = typeof currencyValue === "string" ? currencyValue.toUpperCase() : "";
    const occurredAt = parseOccurredAt(event.created_at);

    if (!Number.isFinite(amount) || amount <= 0 ||
        !/^[A-Z]{3}$/.test(currency) || !occurredAt) {
      return json({ error: "INVALID_PAYMENT_ATTEMPT_OBJECT" }, 400);
    }

    const { data: result, error } = await admin.rpc(
      "apply_verified_payment_attempt_event",
      {
        p_provider: PROVIDER,
        p_provider_event_id: eventId,
        p_provider_payment_id: paymentIntentId,
        p_provider_attempt_id: attemptId,
        p_event_type: eventName,
        p_resulting_attempt_status: attemptStatus,
        p_amount: amount,
        p_currency: currency,
        p_payload_sha256: payloadHash,
        p_provider_occurred_at: occurredAt,
        p_failure_code: failureCode,
      },
    );

    if (error) {
      console.error("Verified Airwallex PaymentAttempt event could not be applied:", error.message);
      return json({ error: "PAYMENT_ATTEMPT_EVENT_APPLY_FAILED" }, 500);
    }
    return json({ received: true, processed: true, scope: "payment_attempt", result });
  }

  // Only definitive PaymentIntent events update the authoritative transaction.
  // A failed PaymentAttempt is handled above and never terminally fails its intent.
  const resultingStatus = paymentStatusForEvent(eventName);
  if (!resultingStatus) {
    return json({ received: true, processed: false, reason: "EVENT_NOT_MAPPED" });
  }

  const paymentId = typeof object.id === "string" ? object.id : "";
  const amount = typeof object.amount === "number" ? object.amount : Number.NaN;
  const currency = typeof object.currency === "string" ? object.currency.toUpperCase() : "";
  if (!paymentId || paymentId.length > 255 ||
      !Number.isFinite(amount) || amount <= 0 ||
      !/^[A-Z]{3}$/.test(currency)) {
    return json({ error: "INVALID_PAYMENT_OBJECT" }, 400);
  }

  const { data: result, error } = await admin.rpc("apply_verified_payment_provider_event", {
    p_provider: PROVIDER,
    p_provider_event_id: eventId,
    p_provider_payment_id: paymentId,
    p_event_type: eventName,
    p_resulting_payment_status: resultingStatus,
    p_amount: amount,
    p_currency: currency,
    p_payload_sha256: payloadHash,
    p_provider_occurred_at: parseOccurredAt(event.created_at),
  });

  if (error) {
    console.error("Verified Airwallex event could not be applied:", error.message);
    return json({ error: "PAYMENT_EVENT_APPLY_FAILED" }, 500);
  }

  return json({ received: true, processed: true, scope: "payment_intent", result });
});
