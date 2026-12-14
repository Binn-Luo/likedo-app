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
    console.error("Order pricing function is missing Supabase environment configuration.");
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
  const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  if (!uuidPattern.test(orderId)) return json({ error: "INVALID_PRICING_REQUEST" }, 400);

  const admin = createClient(url, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await admin.rpc("finalize_order_pricing", {
    p_customer_id: userData.user.id,
    p_order_id: orderId,
  });

  if (error) {
    const message = error.message ?? "";
    const known = [
      "INVALID_PRICING_REQUEST", "ORDER_NOT_FOUND", "ORDER_NOT_PAYABLE",
      "ORDER_RESERVATION_EXPIRED", "SHIPPING_COUNTRY_REQUIRED",
      "CURRENCY_METADATA_NOT_CONFIGURED", "ORDER_HAS_NO_PRICED_ITEMS",
      "PRODUCT_TAX_CATEGORY_NOT_CONFIGURED",
      "SHIPPING_RATE_NOT_CONFIGURED", "TAX_RULE_NOT_CONFIGURED",
      "INVALID_FINAL_ORDER_TOTAL", "FINALIZED_ORDER_QUOTE_MISSING",
    ];
    const code = known.find((candidate) => message.includes(candidate));
    if (code) {
      const status = code === "ORDER_NOT_FOUND" ? 404 :
        code === "CURRENCY_METADATA_NOT_CONFIGURED" ||
        code === "SHIPPING_RATE_NOT_CONFIGURED" ||
        code === "TAX_RULE_NOT_CONFIGURED" ? 422 : 409;
      return json({ error: code }, status);
    }
    console.error("Order pricing failed:", message);
    return json({ error: "ORDER_PRICING_FAILED" }, 500);
  }

  return json({
    quote: data,
    pricing_finalized: true,
    payment_ready: false,
    next_step: "PAYMENT_PROVIDER_NOT_CONFIGURED",
  });
});
