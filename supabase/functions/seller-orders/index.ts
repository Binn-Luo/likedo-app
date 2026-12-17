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
    console.error("Seller orders function is missing Supabase environment configuration.");
    return json({ error: "SERVER_CONFIGURATION_ERROR" }, 500);
  }

  const authClient = createClient(url, publishableKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: authError } = await authClient.auth.getUser(token);
  if (authError || !userData.user) return json({ error: "INVALID_SESSION" }, 401);
  const sellerId = userData.user.id;

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "INVALID_JSON" }, 400);
  }
  const action = typeof body.action === "string" ? body.action : "list";
  const admin = createClient(url, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  if (action === "list") {
    const { data: lines, error: lineError } = await admin
      .from("order_items")
      .select("id,order_id,product_id,product_title_snapshot,variant_title_snapshot,sku_snapshot,quantity,unit_price,line_total,created_at")
      .eq("seller_id", sellerId)
      .order("created_at", { ascending: false })
      .limit(200);
    if (lineError) {
      console.error("Seller order lines query failed:", lineError.message);
      return json({ error: "ORDERS_QUERY_FAILED" }, 500);
    }
    const orderIds = [...new Set((lines ?? []).map((line) => line.order_id as string))];
    if (orderIds.length === 0) return json({ orders: [] });

    const [{ data: orders, error: orderError }, { data: shipments, error: shipmentError }] =
      await Promise.all([
        admin.from("orders")
          .select("id,order_number,currency,subtotal,tax_total,shipping_total,grand_total,order_status,placed_at,shipping_address_snapshot,reservation_expires_at")
          .in("id", orderIds),
        admin.from("order_shipments")
          .select("id,order_id,carrier,tracking_number,shipment_status,shipped_at,delivered_at")
          .eq("seller_id", sellerId)
          .in("order_id", orderIds),
      ]);
    if (orderError || shipmentError) {
      console.error("Seller order headers or shipments query failed:", orderError?.message ?? shipmentError?.message);
      return json({ error: "ORDERS_QUERY_FAILED" }, 500);
    }

    const shipmentByOrder = new Map((shipments ?? []).map((item) => [item.order_id, item]));
    const result = (orders ?? []).map((order) => ({
      ...order,
      items: (lines ?? []).filter((line) => line.order_id === order.id),
      shipment: shipmentByOrder.get(order.id) ?? null,
    }));
    return json({ orders: result });
  }

  const orderId = typeof body.order_id === "string" ? body.order_id : "";
  if (!orderId) return json({ error: "ORDER_ID_REQUIRED" }, 400);
  if (!["mark_processing", "mark_shipped"].includes(action)) {
    return json({ error: "UNKNOWN_ACTION" }, 400);
  }

  let carrier: string | null = null;
  let trackingNumber: string | null = null;
  if (action === "mark_shipped") {
    carrier = typeof body.carrier === "string" ? body.carrier.trim() : "";
    trackingNumber = typeof body.tracking_number === "string" ? body.tracking_number.trim() : "";
    if (!carrier || !trackingNumber || carrier.length > 80 || trackingNumber.length > 120) {
      return json({ error: "CARRIER_AND_TRACKING_REQUIRED" }, 422);
    }
  }

  // The database RPC locks the parent order and applies shipment + parent status
  // changes in one transaction. The seller ID comes only from the verified JWT.
  const { data, error } = await admin.rpc("seller_update_order_fulfillment", {
    p_seller_id: sellerId,
    p_order_id: orderId,
    p_action: action,
    p_carrier: carrier,
    p_tracking_number: trackingNumber,
  });
  if (error) {
    const message = error.message ?? "";
    const known = [
      "ORDER_NOT_FOUND",
      "ORDER_NOT_PAID",
      "SHIPMENT_ALREADY_DISPATCHED",
      "CARRIER_AND_TRACKING_REQUIRED",
      "UNKNOWN_ACTION",
    ];
    const code = known.find((item) => message.includes(item));
    if (code) {
      const status = code === "ORDER_NOT_FOUND" ? 404
        : code === "CARRIER_AND_TRACKING_REQUIRED" ? 422 : 409;
      return json({ error: code }, status);
    }
    console.error("Atomic seller fulfillment RPC failed:", message);
    return json({ error: "FULFILLMENT_UPDATE_FAILED" }, 500);
  }
  if (!data || typeof data !== "object") {
    return json({ error: "INVALID_FULFILLMENT_RESPONSE" }, 500);
  }
  return json(data);
});
