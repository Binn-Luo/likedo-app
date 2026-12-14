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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);

  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.toLowerCase().startsWith("bearer ") ? authorization.slice(7).trim() : "";
  if (!token || token === authorization) return json({ error: "AUTH_REQUIRED" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const publishableKey =
    namedKey(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS")) ??
    Deno.env.get("SUPABASE_ANON_KEY");
  const secretKey =
    namedKey(Deno.env.get("SUPABASE_SECRET_KEYS")) ??
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !publishableKey || !secretKey) {
    console.error("Payment intent function is missing Supabase environment configuration.");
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

  const orderId = typeof body.order_id === "string" ? body.order_id : "";
  const idempotencyKey = typeof body.idempotency_key === "string" ? body.idempotency_key : "";
  const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  if (!uuidPattern.test(orderId) || idempotencyKey.length < 8 || idempotencyKey.length > 120) {
    return json({ error: "INVALID_PAYMENT_INTENT_REQUEST" }, 400);
  }

  const admin = createClient(url, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await admin.rpc("create_payment_intent", {
    p_customer_id: userData.user.id,
    p_order_id: orderId,
    p_idempotency_key: idempotencyKey,
  });

  if (error) {
    const message = error.message ?? "";
    const known = [
      "INVALID_PAYMENT_INTENT_REQUEST",
      "ORDER_NOT_FOUND",
      "PAYMENT_IDEMPOTENCY_CONFLICT",
      "ORDER_NOT_PAYABLE",
      "ORDER_PRICING_NOT_FINALIZED",
      "ORDER_RESERVATION_EXPIRED",
      "INVALID_ORDER_TOTAL",
      "PAYMENT_INTENT_ALREADY_EXISTS",
    ];
    const code = known.find((candidate) => message.includes(candidate));
    if (code) return json({ error: code }, code === "ORDER_NOT_FOUND" ? 404 : 409);
    console.error("Payment intent creation failed:", message);
    return json({ error: "PAYMENT_INTENT_CREATE_FAILED" }, 500);
  }

  // No provider is configured yet. This is a safe server-side intent record,
  // not a payment authorization, charge, or confirmation.
  return json({
    payment_intent: data,
    payment_ready: false,
    reason: "PAYMENT_PROVIDER_NOT_CONFIGURED",
  }, 202);
});
