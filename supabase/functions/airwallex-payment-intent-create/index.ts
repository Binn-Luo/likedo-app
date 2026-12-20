import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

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

function getSupabaseKeys() {
  return {
    publishableKey:
      namedKey(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS")) ??
      Deno.env.get("SUPABASE_ANON_KEY"),
    secretKey:
      namedKey(Deno.env.get("SUPABASE_SECRET_KEYS")) ??
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),
  };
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
  if (cachedToken && cachedToken.expiresAt - 60_000 > now) {
    return cachedToken.token;
  }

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

async function callAirwallex(
  baseUrl: string,
  token: string,
  path: string,
  init: RequestInit,
): Promise<{ response: Response; payload: Record<string, unknown> | null }> {
  const response = await fetch(`${baseUrl}${path}`, {
    ...init,
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
      ...(init.headers ?? {}),
    },
    signal: AbortSignal.timeout(15_000),
  });
  return { response, payload: await parseJson(response) };
}

function safeAmount(raw: unknown, minorUnit: number): number | null {
  const amount = typeof raw === "number" || typeof raw === "string" ? Number(raw) : Number.NaN;
  if (!Number.isFinite(amount) || amount <= 0 || !Number.isInteger(minorUnit) ||
      minorUnit < 0 || minorUnit > 4) return null;
  const factor = 10 ** minorUnit;
  const scaled = amount * factor;
  if (!Number.isSafeInteger(Math.round(scaled)) ||
      Math.abs(scaled - Math.round(scaled)) > 1e-7) return null;
  return Number(amount.toFixed(minorUnit));
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);

  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.replace(/^Bearer\s+/i, "");
  if (!token || token === authorization) return json({ error: "AUTH_REQUIRED" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const { publishableKey, secretKey } = getSupabaseKeys();
  if (!supabaseUrl || !publishableKey || !secretKey) {
    console.error("Airwallex payment endpoint is missing Supabase configuration.");
    return json({ error: "SERVER_CONFIGURATION_ERROR" }, 500);
  }

  const authClient = createClient(supabaseUrl, publishableKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: authError } = await authClient.auth.getUser(token);
  if (authError || !userData.user) return json({ error: "INVALID_SESSION" }, 401);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "INVALID_JSON" }, 400);
  }
  const paymentIntentId =
    typeof body.payment_intent_id === "string" ? body.payment_intent_id : "";
  if (!uuidPattern.test(paymentIntentId)) {
    return json({ error: "INVALID_PAYMENT_INTENT_REQUEST" }, 400);
  }

  const baseUrl = airwallexBaseUrl();
  if (!baseUrl) return json({ error: "AIRWALLEX_ENVIRONMENT_INVALID" }, 503);
  if (!Deno.env.get("AIRWALLEX_CLIENT_ID") || !Deno.env.get("AIRWALLEX_API_KEY")) {
    return json({ error: "AIRWALLEX_CREDENTIALS_NOT_CONFIGURED" }, 503);
  }

  const admin = createClient(supabaseUrl, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: intent, error: intentError } = await admin
    .from("payment_intents")
    .select("id, order_id, customer_id, amount, currency, provider, provider_intent_id")
    .eq("id", paymentIntentId)
    .maybeSingle();

  if (intentError) {
    console.error("Payment intent lookup failed:", intentError.message);
    return json({ error: "PAYMENT_INTENT_LOOKUP_FAILED" }, 500);
  }
  if (!intent || intent.customer_id !== userData.user.id) {
    return json({ error: "PAYMENT_INTENT_NOT_FOUND" }, 404);
  }
  if (intent.provider && intent.provider !== "airwallex") {
    return json({ error: "PAYMENT_PROVIDER_MISMATCH" }, 409);
  }

  const { data: prepared, error: prepareError } = await admin.rpc(
    "prepare_payment_transaction_for_intent",
    { p_payment_intent_id: paymentIntentId, p_provider: "airwallex" },
  );
  if (prepareError) {
    const message = prepareError.message ?? "";
    const known = [
      "PAYMENT_INTENT_NOT_FOUND", "PAYMENT_TRANSACTION_IDEMPOTENCY_CONFLICT",
      "PAYMENT_INTENT_ALREADY_LINKED", "PAYMENT_PROVIDER_MISMATCH",
      "PAYMENT_INTENT_NOT_ACTIVE", "ORDER_NOT_PAYABLE_FOR_PAYMENT",
      "PAYMENT_TRANSACTION_NOT_ACTIVE",
    ];
    const code = known.find((candidate) => message.includes(candidate));
    if (code) return json({ error: code }, 409);
    console.error("Local payment transaction preparation failed:", message);
    return json({ error: "PAYMENT_TRANSACTION_PREPARATION_FAILED" }, 500);
  }

  const transactionId = typeof prepared?.payment_transaction_id === "string"
    ? prepared.payment_transaction_id
    : "";
  if (!uuidPattern.test(transactionId)) {
    return json({ error: "PAYMENT_TRANSACTION_PREPARATION_INVALID" }, 500);
  }

  const { data: transaction, error: transactionError } = await admin
    .from("payment_transactions")
    .select("id, order_id, customer_id, provider, provider_payment_id, amount, currency, payment_status")
    .eq("id", transactionId)
    .maybeSingle();
  if (transactionError || !transaction) {
    console.error("Prepared payment transaction could not be loaded:", transactionError?.message);
    return json({ error: "PAYMENT_TRANSACTION_LOOKUP_FAILED" }, 500);
  }
  if (transaction.customer_id !== userData.user.id ||
      transaction.provider !== "airwallex" ||
      transaction.order_id !== intent.order_id ||
      Number(transaction.amount) !== Number(intent.amount) ||
      transaction.currency !== intent.currency ||
      !["created", "requires_action", "processing"].includes(transaction.payment_status)) {
    return json({ error: "PAYMENT_TRANSACTION_INVARIANT_FAILED" }, 409);
  }

  const { data: order, error: orderError } = await admin
    .from("orders")
    .select("order_number")
    .eq("id", intent.order_id)
    .maybeSingle();
  if (orderError || !order) {
    console.error("Payment order lookup failed:", orderError?.message);
    return json({ error: "ORDER_NOT_FOUND" }, 404);
  }

  const { data: currencyMetadata, error: currencyError } = await admin
    .from("commerce_currency_metadata")
    .select("minor_unit")
    .eq("currency", intent.currency)
    .eq("is_active", true)
    .maybeSingle();
  if (currencyError || !currencyMetadata) {
    return json({ error: "CURRENCY_METADATA_NOT_CONFIGURED" }, 409);
  }
  const amount = safeAmount(intent.amount, Number(currencyMetadata.minor_unit));
  if (amount === null) return json({ error: "PAYMENT_AMOUNT_PRECISION_INVALID" }, 409);

  const merchantOrderId = typeof order.order_number === "string" && order.order_number.length <= 64
    ? order.order_number
    : intent.order_id;
  const requestId = `likedo-${transaction.id}`;
  let providerIntentId = typeof transaction.provider_payment_id === "string"
    ? transaction.provider_payment_id
    : "";
  let providerPayload: Record<string, unknown> | null = null;
  let providerReferenceNeedsPersistence = false;

  try {
    const accessToken = await getAirwallexToken(baseUrl);
    if (providerIntentId) {
      const result = await callAirwallex(
        baseUrl,
        accessToken,
        `/api/v1/pa/payment_intents/${encodeURIComponent(providerIntentId)}`,
        { method: "GET" },
      );
      if (!result.response.ok) {
        console.error("Airwallex PaymentIntent retrieval failed; HTTP status:", result.response.status);
        return json({ error: "AIRWALLEX_PAYMENT_RETRIEVAL_FAILED" }, 502);
      }
      providerPayload = result.payload;
    } else {
      const result = await callAirwallex(
        baseUrl,
        accessToken,
        "/api/v1/pa/payment_intents/create",
        {
          method: "POST",
          body: JSON.stringify({
            amount,
            currency: intent.currency,
            merchant_order_id: merchantOrderId,
            request_id: requestId,
            metadata: {
              likedo_payment_intent_id: intent.id,
              likedo_payment_transaction_id: transaction.id,
            },
          }),
        },
      );
      if (!result.response.ok) {
        console.error("Airwallex PaymentIntent creation failed; HTTP status:", result.response.status);
        return json({ error: "AIRWALLEX_PAYMENT_CREATE_FAILED" }, 502);
      }
      providerPayload = result.payload;
      providerIntentId = typeof providerPayload?.id === "string" ? providerPayload.id : "";
      if (!providerIntentId) return json({ error: "AIRWALLEX_PAYMENT_RESPONSE_INVALID" }, 502);

      providerReferenceNeedsPersistence = true;
    }

    const returnedIntentId = typeof providerPayload?.id === "string"
      ? providerPayload.id
      : "";
    const providerAmount = Number(providerPayload?.amount);
    const providerCurrency = typeof providerPayload?.currency === "string"
      ? providerPayload.currency.toUpperCase()
      : "";
    if (returnedIntentId !== providerIntentId || !Number.isFinite(providerAmount) ||
        providerAmount !== amount || providerCurrency !== intent.currency) {
      console.error("Airwallex PaymentIntent response did not match the local reference, amount, or currency.");
      return json({ error: "AIRWALLEX_PAYMENT_RESPONSE_MISMATCH" }, 502);
    }

    if (providerReferenceNeedsPersistence) {
      const { data: updatedTransaction, error: persistError } = await admin
        .from("payment_transactions")
        .update({ provider_payment_id: providerIntentId })
        .eq("id", transaction.id)
        .eq("provider", "airwallex")
        .is("provider_payment_id", null)
        .select("id")
        .maybeSingle();

      if (persistError || !updatedTransaction) {
        const { data: currentTransaction } = await admin
          .from("payment_transactions")
          .select("provider_payment_id")
          .eq("id", transaction.id)
          .maybeSingle();
        if (currentTransaction?.provider_payment_id !== providerIntentId) {
          console.error("Airwallex PaymentIntent exists but local reference persistence is pending.", {
            paymentTransactionId: transaction.id,
            providerPaymentIntentId: providerIntentId,
          });
          return json({ error: "PROVIDER_PAYMENT_CREATED_PERSISTENCE_PENDING" }, 503);
        }
      }
    }

    const clientSecret = typeof providerPayload?.client_secret === "string"
      ? providerPayload.client_secret
      : "";
    if (!providerIntentId || !clientSecret) {
      return json({ error: "AIRWALLEX_CLIENT_SECRET_UNAVAILABLE" }, 502);
    }

    if (intent.provider_intent_id && intent.provider_intent_id !== providerIntentId) {
      return json({ error: "PAYMENT_INTENT_PROVIDER_REFERENCE_CONFLICT" }, 409);
    }
    const intentUpdate = admin
      .from("payment_intents")
      .update({ provider: "airwallex", provider_intent_id: providerIntentId })
      .eq("id", intent.id)
      .eq("customer_id", userData.user.id);
    const { data: updatedIntent, error: intentPersistError } = intent.provider_intent_id
      ? await intentUpdate.eq("provider_intent_id", intent.provider_intent_id).select("id").maybeSingle()
      : await intentUpdate.is("provider_intent_id", null).select("id").maybeSingle();
    if (intentPersistError || !updatedIntent) {
      const { data: currentIntent } = await admin
        .from("payment_intents")
        .select("provider_intent_id")
        .eq("id", intent.id)
        .maybeSingle();
      if (currentIntent?.provider_intent_id !== providerIntentId) {
        console.error("Provider PaymentIntent reference persistence failed:", intentPersistError?.message);
        return json({ error: "PAYMENT_INTENT_PROVIDER_REFERENCE_CONFLICT" }, 409);
      }
    }

    return json({
      payment_ready: true,
      provider: "airwallex",
      environment: Deno.env.get("AIRWALLEX_ENVIRONMENT")?.toLowerCase() === "production"
        ? "production"
        : "sandbox",
      payment_intent_id: providerIntentId,
      client_secret: clientSecret,
      amount,
      currency: intent.currency,
      payment_transaction_id: transaction.id,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "UNKNOWN_ERROR";
    console.error("Airwallex checkout initialization failed:", message);
    return json({
      error: message === "AIRWALLEX_CREDENTIALS_NOT_CONFIGURED"
        ? "AIRWALLEX_CREDENTIALS_NOT_CONFIGURED"
        : "AIRWALLEX_CHECKOUT_INITIALIZATION_FAILED",
    }, 502);
  }
});
