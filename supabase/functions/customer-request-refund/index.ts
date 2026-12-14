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
  const token = authorization.replace(/^Bearer\s+/i, "");
  if (!token || token === authorization) return json({ error: "AUTH_REQUIRED" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const publishableKey =
    namedKey(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS")) ??
    Deno.env.get("SUPABASE_ANON_KEY");
  const secretKey =
    namedKey(Deno.env.get("SUPABASE_SECRET_KEYS")) ??
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!url || !publishableKey || !secretKey) {
    console.error("Refund request function is missing Supabase environment configuration.");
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
  const paymentId = typeof body.payment_transaction_id === "string" ? body.payment_transaction_id : "";
  const amount = typeof body.amount === "number" ? body.amount : Number.NaN;
  const reason = typeof body.reason_code === "string" ? body.reason_code.trim() : "";
  const idempotencyKey = typeof body.idempotency_key === "string" ? body.idempotency_key.trim() : "";

  if (!orderId || !paymentId || !Number.isFinite(amount) || amount <= 0 ||
      !reason || reason.length > 80 || idempotencyKey.length < 8 || idempotencyKey.length > 120) {
    return json({ error: "REFUND_REQUEST_INVALID" }, 422);
  }

  const admin = createClient(url, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await admin.rpc("customer_request_refund", {
    p_customer_id: userData.user.id,
    p_order_id: orderId,
    p_payment_transaction_id: paymentId,
    p_amount: amount,
    p_reason_code: reason,
    p_idempotency_key: idempotencyKey,
  });

  if (error) {
    const message = error.message ?? "";
    const known = [
      "REFUND_REQUEST_INVALID", "REFUND_AMOUNT_INVALID", "REFUND_REASON_INVALID",
      "REFUND_IDEMPOTENCY_INVALID", "REFUND_IDEMPOTENCY_CONFLICT",
      "ORDER_NOT_FOUND", "ORDER_NOT_REFUNDABLE", "PAYMENT_NOT_FOUND",
      "PAYMENT_NOT_VERIFIED", "PAYMENT_CURRENCY_MISMATCH",
      "REFUND_AMOUNT_EXCEEDS_REMAINING",
    ];
    const code = known.find((candidate) => message.includes(candidate));
    if (code) return json({ error: code }, code === "ORDER_NOT_FOUND" || code === "PAYMENT_NOT_FOUND" ? 404 : 422);
    console.error("Customer refund request failed:", message);
    return json({ error: "REFUND_REQUEST_FAILED" }, 500);
  }

  return json({ refund: data, provider_refund_started: false });
});
