import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const PROVIDER = "airwallex";
const MAX_BODY_BYTES = 256 * 1024;
const MAX_TIMESTAMP_SKEW_MS = 5 * 60 * 1000;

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

function constantTimeHexEqual(left: string, right: string): boolean {
  if (!/^[0-9a-f]{64}$/i.test(left) || !/^[0-9a-f]{64}$/i.test(right)) {
    return false;
  }
  let mismatch = 0;
  for (let index = 0; index < 64; index++) {
    mismatch |= left.toLowerCase().charCodeAt(index) ^ right.toLowerCase().charCodeAt(index);
  }
  return mismatch === 0;
}

async function verifySignature(
  timestamp: string,
  rawBody: string,
  signature: string,
  secret: string,
): Promise<boolean> {
  if (!/^\d{10,16}$/.test(timestamp)) return false;
  const timestampMs = Number(timestamp);
  if (!Number.isSafeInteger(timestampMs) ||
      Math.abs(Date.now() - timestampMs) > MAX_TIMESTAMP_SKEW_MS) {
    return false;
  }

  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  // Airwallex requires the exact timestamp string followed by the untouched raw body.
  const digest = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(timestamp + rawBody),
  );
  return constantTimeHexEqual(bytesToHex(digest), signature);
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
    verified = await verifySignature(timestamp, rawBody, signature, secret);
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

  if (!eventId || eventId.length > 255 || !eventName || eventName.length > 120) {
    return json({ error: "INVALID_EVENT_IDENTITY" }, 400);
  }

  // Only terminal or actionable PaymentIntent events are mapped into the existing
  // ledger. Unknown event types are acknowledged after signature verification.
  const statusByEvent: Record<string, string> = {
    "payment_intent.requires_customer_action": "requires_action",
    "payment_intent.pending": "processing",
    "payment_intent.succeeded": "succeeded",
    "payment_intent.cancelled": "cancelled",
  };
  const resultingStatus = statusByEvent[eventName];
  if (!resultingStatus) {
    return json({ received: true, processed: false, reason: "EVENT_NOT_MAPPED" });
  }

  const paymentId = typeof object?.id === "string" ? object.id : "";
  const amount = typeof object?.amount === "number" ? object.amount : Number.NaN;
  const currency = typeof object?.currency === "string" ? object.currency.toUpperCase() : "";
  if (!paymentId || paymentId.length > 255 ||
      !Number.isFinite(amount) || amount <= 0 ||
      !/^[A-Z]{3}$/.test(currency)) {
    return json({ error: "INVALID_PAYMENT_OBJECT" }, 400);
  }

  const payloadHash = bytesToHex(await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(rawBody),
  ));
  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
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
    // Non-2xx prompts Airwallex to retry. Do not acknowledge an event that the
    // authoritative transaction ledger could not safely apply.
    console.error("Verified Airwallex event could not be applied:", error.message);
    return json({ error: "PAYMENT_EVENT_APPLY_FAILED" }, 500);
  }

  return json({ received: true, processed: true, result });
});
