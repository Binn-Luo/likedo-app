import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { decidePaymentIntentReconciliation, type LocalPaymentStatus } from "./reconciliation_policy.ts";
import { isProviderSnapshotFresh } from "./reconciliation_snapshot.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const localStatuses = new Set<LocalPaymentStatus>([
  "created", "requires_action", "processing", "succeeded",
  "failed", "cancelled", "partially_refunded", "refunded",
]);
type CachedToken = { token: string; expiresAt: number };
let cachedToken: CachedToken | null = null;

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function namedKey(raw: string | undefined, name = "default"): string | undefined {
  if (!raw) return undefined;
  try {
    const parsed = JSON.parse(raw);
    return typeof parsed?.[name] === "string" ? parsed[name] : undefined;
  } catch {
    return raw;
  }
}

function getSupabaseKeys(): { adminKey?: string; serviceBearerKey?: string } {
  const configuredAdminKey = namedKey(Deno.env.get("SUPABASE_SECRET_KEYS")) ??
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const serviceBearerKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
    (configuredAdminKey?.startsWith("eyJ") ? configuredAdminKey : undefined);
  return { adminKey: configuredAdminKey, serviceBearerKey };
}
function secureEquals(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let difference = 0;
  for (let i = 0; i < a.length; i++) difference |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return difference === 0;
}

function airwallexBaseUrl(): string | null {
  const environment = (Deno.env.get("AIRWALLEX_ENVIRONMENT") ?? "sandbox").trim().toLowerCase();
  if (environment === "sandbox") return "https://api.sandbox.airwallex.com";
  if (environment === "production") return "https://api.airwallex.com";
  return null;
}

async function parseJson(response: Response): Promise<Record<string, unknown> | null> {
  try {
    const value: unknown = await response.json();
    return value && typeof value === "object" && !Array.isArray(value)
      ? value as Record<string, unknown>
      : null;
  } catch {
    return null;
  }
}

async function getAirwallexToken(baseUrl: string): Promise<string> {
  const now = Date.now();
  if (cachedToken && cachedToken.expiresAt - 60_000 > now) return cachedToken.token;

  const clientId = Deno.env.get("AIRWALLEX_CLIENT_ID");
  const apiKey = Deno.env.get("AIRWALLEX_API_KEY");
  if (!clientId || !apiKey) throw new Error("AIRWALLEX_CREDENTIALS_NOT_CONFIGURED");

  const headers: Record<string, string> = {
    "x-client-id": clientId,
    "x-api-key": apiKey,
    "Content-Type": "application/json",
  };
  const accountId = Deno.env.get("AIRWALLEX_ACCOUNT_ID")?.trim();
  if (accountId) headers["x-login-as"] = accountId;

  const response = await fetch(`${baseUrl}/api/v1/authentication/login`, {
    method: "POST",
    headers,
    signal: AbortSignal.timeout(10_000),
  });
  const payload = await parseJson(response);
  const token = typeof payload?.token === "string" ? payload.token : "";
  const expiresAt = typeof payload?.expires_at === "string"
    ? Date.parse(payload.expires_at)
    : Number.NaN;
  if (!response.ok || !token || !Number.isFinite(expiresAt) || expiresAt <= now) {
    console.error("Airwallex authentication failed; HTTP status:", response.status);
    throw new Error("AIRWALLEX_AUTHENTICATION_FAILED");
  }
  cachedToken = { token, expiresAt };
  return token;
}

async function sha256Fingerprint(value: {
  paymentIntentId: string;
  amount: number;
  currency: string;
  status: string;
  updatedAt: string;
}): Promise<string> {
  const canonical = JSON.stringify({
    payment_intent_id: value.paymentIntentId,
    amount: value.amount,
    currency: value.currency,
    status: value.status,
    updated_at: value.updatedAt,
  });
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(canonical),
  );
  return Array.from(new Uint8Array(digest), (byte) =>
    byte.toString(16).padStart(2, "0")
  ).join("");
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);

  const { adminKey, serviceBearerKey } = getSupabaseKeys();
  const authorization = req.headers.get("Authorization") ?? "";
  const bearer = authorization.match(/^Bearer\s+(.+)$/i)?.[1] ?? "";
  if (!serviceBearerKey || !bearer || !secureEquals(bearer, serviceBearerKey)) {
    return json({ error: "SERVICE_AUTH_REQUIRED" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  if (!supabaseUrl || !adminKey) return json({ error: "SERVER_CONFIGURATION_ERROR" }, 500);

  const baseUrl = airwallexBaseUrl();
  if (!baseUrl) return json({ error: "AIRWALLEX_ENVIRONMENT_INVALID" }, 503);
  if (!Deno.env.get("AIRWALLEX_CLIENT_ID") || !Deno.env.get("AIRWALLEX_API_KEY")) {
    return json({ error: "AIRWALLEX_CREDENTIALS_NOT_CONFIGURED" }, 503);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "INVALID_JSON" }, 400);
  }
  const transactionId = typeof body.payment_transaction_id === "string"
    ? body.payment_transaction_id
    : "";
  const mode = body.mode === undefined ? "preview" : body.mode;
  if (!uuidPattern.test(transactionId) || (mode !== "preview" && mode !== "apply")) {
    return json({ error: "INVALID_RECONCILIATION_REQUEST" }, 400);
  }

  const admin = createClient(supabaseUrl, adminKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: transaction, error: transactionError } = await admin
    .from("payment_transactions")
    .select("id, order_id, customer_id, provider, provider_payment_id, amount, currency, payment_status")
    .eq("id", transactionId)
    .maybeSingle();

  if (transactionError) {
    console.error("Reconciliation transaction lookup failed:", transactionError.message);
    return json({ error: "PAYMENT_TRANSACTION_LOOKUP_FAILED" }, 500);
  }
  if (!transaction) return json({ error: "PAYMENT_TRANSACTION_NOT_FOUND" }, 404);
  if (transaction.provider !== "airwallex") {
    return json({ error: "PAYMENT_PROVIDER_MISMATCH" }, 409);
  }
  if (!localStatuses.has(transaction.payment_status as LocalPaymentStatus)) {
    return json({ error: "LOCAL_PAYMENT_STATUS_UNSUPPORTED" }, 409);
  }

  const { data: intent, error: intentError } = await admin
    .from("payment_intents")
    .select("id, order_id, customer_id, amount, currency, provider, provider_intent_id, status")
    .eq("payment_transaction_id", transaction.id)
    .maybeSingle();
  if (intentError) {
    console.error("Reconciliation intent lookup failed:", intentError.message);
    return json({ error: "PAYMENT_INTENT_LOOKUP_FAILED" }, 500);
  }
  if (!intent || !transaction.provider_payment_id || !intent.provider_intent_id) {
    return json({ error: "PAYMENT_PROVIDER_REFERENCE_MISSING" }, 409);
  }
  if (intent.provider !== "airwallex" ||
      intent.provider_intent_id !== transaction.provider_payment_id ||
      intent.order_id !== transaction.order_id ||
      intent.customer_id !== transaction.customer_id ||
      Number(intent.amount) !== Number(transaction.amount) ||
      intent.currency !== transaction.currency ||
      intent.status !== transaction.payment_status) {
    return json({ error: "PAYMENT_INTENT_TRANSACTION_LINK_MISMATCH" }, 409);
  }

  try {
    const accessToken = await getAirwallexToken(baseUrl);
    const response = await fetch(
      `${baseUrl}/api/v1/pa/payment_intents/${encodeURIComponent(transaction.provider_payment_id)}`,
      {
        method: "GET",
        headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
        signal: AbortSignal.timeout(15_000),
      },
    );
    const snapshot = await parseJson(response);
    if (!response.ok || !snapshot) {
      console.error("Airwallex reconciliation retrieval failed; HTTP status:", response.status);
      return json({ error: "AIRWALLEX_RETRIEVAL_FAILED", retryable: response.status >= 500 || response.status === 429 }, 502);
    }

    if (snapshot.id !== transaction.provider_payment_id) {
      return json({ error: "AIRWALLEX_REFERENCE_MISMATCH", review_required: true }, 409);
    }

    // Read the latest webhook after retrieving the provider snapshot. If a newer
    // provider event raced with this GET, the snapshot is treated as stale.
    const { data: latestEvent, error: eventError } = await admin
      .from("payment_provider_events")
      .select("provider_occurred_at, received_at")
      .eq("provider", "airwallex")
      .eq("payment_transaction_id", transaction.id)
      .order("received_at", { ascending: false })
      .limit(1)
      .maybeSingle();
    if (eventError) {
      console.error("Reconciliation event lookup failed:", eventError.message);
      return json({ error: "PAYMENT_EVENT_LOOKUP_FAILED" }, 500);
    }

    const providerUpdatedAt = typeof snapshot.updated_at === "string" ? snapshot.updated_at : null;
    const providerStatus = typeof snapshot.status === "string" ? snapshot.status : "UNKNOWN";
    const providerAmount = typeof snapshot.amount === "number" ? snapshot.amount : Number.NaN;
    const providerCurrency = typeof snapshot.currency === "string"
      ? snapshot.currency.toUpperCase()
      : "";
    const decision = decidePaymentIntentReconciliation({
      localStatus: transaction.payment_status as LocalPaymentStatus,
      providerStatus,
      amountMatches: Number.isFinite(providerAmount) &&
        providerAmount === Number(transaction.amount),
      currencyMatches: providerCurrency === transaction.currency,
      snapshotIsFresh: isProviderSnapshotFresh({
        providerUpdatedAt,
        latestEventOccurredAt: latestEvent
          ? (typeof latestEvent.provider_occurred_at === "string"
            ? latestEvent.provider_occurred_at
            : null)
          : null,
        latestEventExists: Boolean(latestEvent),
      }),
    });

    if (mode === "preview") {
      return json({
        read_only: true,
        applied: false,
        payment_transaction_id: transaction.id,
        payment_intent_id: intent.id,
        provider: "airwallex",
        provider_status: providerStatus,
        provider_updated_at: providerUpdatedAt,
        local_status: transaction.payment_status,
        decision,
        next_step: "Submit mode=apply through this service-only endpoint to request the audited database operation.",
      });
    }

    if (!providerUpdatedAt || !Number.isFinite(providerAmount) || !providerCurrency) {
      return json({ error: "PROVIDER_SNAPSHOT_INCOMPLETE", review_required: true }, 409);
    }
    const snapshotFingerprint = await sha256Fingerprint({
      paymentIntentId: intent.id,
      amount: providerAmount,
      currency: providerCurrency,
      status: providerStatus,
      updatedAt: providerUpdatedAt,
    });
    const { data: applied, error: applyError } = await admin.rpc(
      "apply_airwallex_payment_reconciliation",
      {
        p_payment_transaction_id: transaction.id,
        p_provider_payment_id: transaction.provider_payment_id,
        p_expected_local_status: transaction.payment_status,
        p_provider_status: providerStatus,
        p_provider_amount: providerAmount,
        p_provider_currency: providerCurrency,
        p_provider_updated_at: providerUpdatedAt,
        p_snapshot_fingerprint: snapshotFingerprint,
      },
    );
    if (applyError || !applied || typeof applied !== "object") {
      console.error("Airwallex reconciliation apply failed:", applyError?.message ?? "EMPTY_RPC_RESULT");
      return json({ error: "RECONCILIATION_APPLY_FAILED", retryable: true }, 503);
    }
    return json({
      read_only: false,
      applied: applied.applied === true,
      payment_transaction_id: transaction.id,
      payment_intent_id: intent.id,
      provider: "airwallex",
      provider_status: providerStatus,
      provider_updated_at: providerUpdatedAt,
      local_status: applied.payment_status,
      order_status: applied.order_status,
      decision: {
        action: applied.decision,
        reason: applied.reason,
      },
      duplicate: applied.duplicate === true,
      audit_id: applied.audit_id,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "UNKNOWN_ERROR";
    console.error("Airwallex reconciliation retrieval failed:", message);
    return json({
      error: message === "AIRWALLEX_CREDENTIALS_NOT_CONFIGURED"
        ? "AIRWALLEX_CREDENTIALS_NOT_CONFIGURED"
        : "AIRWALLEX_RECONCILIATION_UNAVAILABLE",
      retryable: true,
    }, 503);
  }
});
