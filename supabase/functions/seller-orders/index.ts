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

  const { data: ownedLine, error: ownedError } = await admin
    .from("order_items")
    .select("id")
    .eq("order_id", orderId)
    .eq("seller_id", sellerId)
    .limit(1)
    .maybeSingle();
  if (ownedError || !ownedLine) return json({ error: "ORDER_NOT_FOUND" }, 404);

  const { data: order, error: orderError } = await admin
    .from("orders")
    .select("id,order_status")
    .eq("id", orderId)
    .maybeSingle();
  if (orderError || !order) return json({ error: "ORDER_NOT_FOUND" }, 404);
  if (!["paid", "processing"].includes(order.order_status)) {
    return json({ error: "ORDER_NOT_PAID" }, 409);
  }

  if (action === "mark_processing") {
    const { data: currentShipment, error: currentShipmentError } = await admin
      .from("order_shipments")
      .select("shipment_status")
      .eq("order_id", orderId)
      .eq("seller_id", sellerId)
      .maybeSingle();
    if (currentShipmentError) return json({ error: "SHIPMENT_QUERY_FAILED" }, 500);
    if (["shipped", "delivered"].includes(currentShipment?.shipment_status ?? "")) {
      return json({ error: "SHIPMENT_ALREADY_DISPATCHED" }, 409);
    }
    const { error } = await admin.from("order_shipments").upsert({
      order_id: orderId,
      seller_id: sellerId,
      shipment_status: "preparing",
    }, { onConflict: "order_id,seller_id" });
    if (error) {
      console.error("Seller processing update failed:", error.message);
      return json({ error: "SHIPMENT_UPDATE_FAILED" }, 500);
    }
    if (order.order_status === "paid") {
      const { error: orderUpdateError } = await admin.from("orders")
        .update({ order_status: "processing", updated_at: new Date().toISOString() })
        .eq("id", orderId)
        .eq("order_status", "paid");
      if (orderUpdateError) {
        console.error("Order processing status update failed:", orderUpdateError.message);
        return json({ error: "ORDER_STATUS_UPDATE_FAILED" }, 500);
      }
    }
    return json({ updated: true, shipment_status: "preparing" });
  }

  if (action === "mark_shipped") {
    const carrier = typeof body.carrier === "string" ? body.carrier.trim() : "";
    const trackingNumber = typeof body.tracking_number === "string" ? body.tracking_number.trim() : "";
    if (!carrier || !trackingNumber || carrier.length > 80 || trackingNumber.length > 120) {
      return json({ error: "CARRIER_AND_TRACKING_REQUIRED" }, 422);
    }
    const { data: existingShipment, error: existingShipmentError } = await admin
      .from("order_shipments")
      .select("shipment_status")
      .eq("order_id", orderId)
      .eq("seller_id", sellerId)
      .maybeSingle();
    if (existingShipmentError) return json({ error: "SHIPMENT_QUERY_FAILED" }, 500);
    if (["shipped", "delivered"].includes(existingShipment?.shipment_status ?? "")) {
      return json({ error: "SHIPMENT_ALREADY_DISPATCHED" }, 409);
    }

    const { error: shipmentWriteError } = await admin.from("order_shipments").upsert({
      order_id: orderId,
      seller_id: sellerId,
      carrier,
      tracking_number: trackingNumber,
      shipment_status: "shipped",
      shipped_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    }, { onConflict: "order_id,seller_id" });
    if (shipmentWriteError) {
      console.error("Seller shipment update failed:", shipmentWriteError.message);
      return json({ error: "SHIPMENT_UPDATE_FAILED" }, 500);
    }

    const [
      { data: sellers, error: sellersError },
      { data: allShipments, error: allShipmentsError },
    ] = await Promise.all([
      admin.from("order_items").select("seller_id").eq("order_id", orderId),
      admin.from("order_shipments").select("seller_id,shipment_status").eq("order_id", orderId),
    ]);
    if (sellersError || allShipmentsError) {
      console.error("Could not verify all seller shipments:", sellersError?.message ?? allShipmentsError?.message);
      return json({ error: "SHIPMENT_STATUS_CHECK_FAILED" }, 500);
    }
    const shipmentStates = new Map((allShipments ?? []).map((row) => [row.seller_id, row.shipment_status]));
    const allSellersShipped = [...new Set((sellers ?? []).map((row) => row.seller_id))]
      .every((id) => ["shipped", "delivered"].includes(shipmentStates.get(id) ?? ""));
    if (allSellersShipped) {
      const { error: orderUpdateError } = await admin.from("orders")
        .update({ order_status: "shipped", updated_at: new Date().toISOString() })
        .eq("id", orderId)
        .in("order_status", ["paid", "processing"]);
      if (orderUpdateError) {
        console.error("Order shipped status update failed:", orderUpdateError.message);
        return json({ error: "ORDER_STATUS_UPDATE_FAILED" }, 500);
      }
    }
    return json({ updated: true, shipment_status: "shipped", order_fully_shipped: allSellersShipped });
  }

  return json({ error: "UNKNOWN_ACTION" }, 400);
});
