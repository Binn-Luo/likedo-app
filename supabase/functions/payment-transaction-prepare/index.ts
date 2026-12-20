import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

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

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);

  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.replace(/^Bearer\\s+/i, "");
  if (!token || token === authorization) return json({ error: "AUTH_REQUIRED" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const publishableKey =
    namedKey(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS")) ??
    Deno.env.get("SUPABASE_ANON_KEY");
  const secretKey =
    namedKey(Deno.env.get("SUPABASE_SECRET_KEYS")) ??
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!url || !publishableKey || !secretKey) {
    console.error("Payment transaction preparation is missing Supabase configuration.");
    return json({ error: "SERVER_CONFIGURATION_ERROR" }, 500);
  }

  const authClient = createClient(url, publishableKey, {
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

  // The provider is selected only by trusted server configuration, never by the client.
  const provider = (Deno.env.get("LIKEDO_PAYMENT_PROVIDER") ?? "").trim();
  if (!/^[a-z][a-z0-9_]{1,79}$/.test(provider)) {
    return json({
      error: "PAYMENT_PROVIDER_NOT_CONFIGURED",
      payment_ready: false,
    }, 503);
  }

  const admin = createClient(url, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: intent, error: intentError } = await admin
    .from("payment_intents")
    .select("id, customer_id, provider")
    .eq("id", paymentIntentId)
    .maybeSingle();

  if (intentError) {
    console.error("Payment intent ownership lookup failed:", intentError.message);
    return json({ error: "PAYMENT_INTENT_LOOKUP_FAILED" }, 500);
  }
  if (!intent) return json({ error: "PAYMENT_INTENT_NOT_FOUND" }, 404);
  if (intent.customer_id !== userData.user.id) {
    return json({ error: "PAYMENT_INTENT_NOT_FOUND" }, 404);
  }
  if (intent.provider && intent.provider !== provider) {
    return json({ error: "PAYMENT_PROVIDER_MISMATCH" }, 409);
  }

  const { data, error } = await admin.rpc("prepare_payment_transaction_for_intent", {
    p_payment_intent_id: paymentIntentId,
    p_provider: provider,
  });

  if (error) {
    const message = error.message ?? "";
    const known = [
      "PAYMENT_INTENT_NOT_FOUND",
      "PAYMENT_TRANSACTION_IDEMPOTENCY_CONFLICT",
      "PAYMENT_INTENT_ALREADY_LINKED",
      "PAYMENT_PROVIDER_MISMATCH",
      "PAYMENT_INTENT_NOT_ACTIVE",
      "ORDER_NOT_PAYABLE_FOR_PAYMENT",
      "PAYMENT_TRANSACTION_NOT_ACTIVE",
    ];
    const code = known.find((candidate) => message.includes(candidate));
    if (code) return json({ error: code }, code === "PAYMENT_INTENT_NOT_FOUND" ? 404 : 409);
    console.error("Payment transaction preparation failed:", message);
    return json({ error: "PAYMENT_TRANSACTION_PREPARATION_FAILED" }, 500);
  }

  // This endpoint prepares the local ledger only. It does not call Airwallex,
  // create a provider-side payment, authorize funds, or mark an order paid.
  return json({
    payment_transaction: data,
    payment_ready: false,
    reason: "PROVIDER_API_INTEGRATION_PENDING",
  }, 202);
});
