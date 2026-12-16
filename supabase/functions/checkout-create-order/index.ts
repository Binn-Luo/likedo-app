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
    console.error("Checkout function is missing Supabase environment configuration.");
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

  const addressId = typeof body.address_id === "string" ? body.address_id : "";
  const idempotencyKey = typeof body.idempotency_key === "string" ? body.idempotency_key : "";
  if (!addressId || idempotencyKey.length < 8 || idempotencyKey.length > 120) {
    return json({ error: "INVALID_CHECKOUT_REQUEST" }, 400);
  }

  const admin = createClient(url, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data, error } = await admin.rpc("checkout_create_orders", {
    p_customer_id: userData.user.id,
    p_address_id: addressId,
    p_idempotency_key: idempotencyKey,
  });

  if (error) {
    const message = error.message ?? "";
    const known = [
      "ADDRESS_REQUIRED", "ADDRESS_NOT_FOUND", "INVALID_IDEMPOTENCY_KEY",
      "CART_EMPTY", "PRODUCT_UNAVAILABLE", "PRODUCT_CURRENCY_CHANGED", "VARIANT_UNAVAILABLE",
      "INSUFFICIENT_STOCK", "INSUFFICIENT_VARIANT_STOCK", "VARIANT_REQUIRED",
    ];
    const code = known.find((candidate) => message.includes(candidate));
    if (code) return json({ error: code }, code === "CART_EMPTY" ? 409 : 422);
    console.error("Checkout order creation failed:", message);
    return json({ error: "CHECKOUT_FAILED" }, 500);
  }

  return json({ orders: data, pricing_status: "estimate_only" });
});
