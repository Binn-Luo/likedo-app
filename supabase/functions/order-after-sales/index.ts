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
    console.error("After-sales function is missing Supabase environment configuration.");
    return json({ error: "SERVER_CONFIGURATION_ERROR" }, 500);
  }

  const authClient = createClient(url, publishableKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: authError } = await authClient.auth.getUser(token);
  if (authError || !userData.user) return json({ error: "INVALID_SESSION" }, 401);
  const userId = userData.user.id;

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "INVALID_JSON" }, 400);
  }

  const admin = createClient(url, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const action = typeof body.action === "string" ? body.action : "customer_list";

  if (action === "customer_list" || action === "seller_list") {
    let query = admin.from("order_return_requests")
      .select("id,order_id,order_item_id,request_number,requested_quantity,requested_amount,currency,reason_code,reason_details,request_status,seller_response,resolution_note,created_at,updated_at,reviewed_at,closed_at")
      .order("created_at", { ascending: false })
      .limit(100);
    query = action === "customer_list"
      ? query.eq("customer_id", userId)
      : query.eq("seller_id", userId);
    const { data, error } = await query;
    if (error) {
      console.error("After-sales list query failed:", error.message);
      return json({ error: "AFTER_SALES_QUERY_FAILED" }, 500);
    }
    return json({ requests: data ?? [] });
  }

  if (action === "create_request") {
    const itemId = typeof body.order_item_id === "string" ? body.order_item_id : "";
    const quantity = Number(body.quantity);
    const reason = typeof body.reason_code === "string" ? body.reason_code : "";
    const details = typeof body.reason_details === "string" ? body.reason_details.trim() : "";
    const allowedReasons = ["damaged", "not_as_described", "wrong_item", "missing_item", "not_received", "changed_mind", "other"];
    if (!itemId || !Number.isInteger(quantity) || quantity < 1 || !allowedReasons.includes(reason) || details.length > 1000) {
      return json({ error: "INVALID_RETURN_REQUEST" }, 422);
    }

    const { data: item, error: itemError } = await admin.from("order_items")
      .select("id,order_id,seller_id,quantity,unit_price")
      .eq("id", itemId)
      .maybeSingle();
    if (itemError || !item) return json({ error: "ORDER_ITEM_NOT_FOUND" }, 404);

    const { data: order, error: orderError } = await admin.from("orders")
      .select("id,customer_id,currency,order_status")
      .eq("id", item.order_id)
      .maybeSingle();
    if (orderError || !order || order.customer_id !== userId) return json({ error: "ORDER_NOT_FOUND" }, 404);
    if (!["paid", "processing", "shipped", "delivered", "partially_refunded"].includes(order.order_status)) {
      return json({ error: "ORDER_NOT_ELIGIBLE_FOR_AFTER_SALES" }, 409);
    }
    if (quantity > item.quantity) return json({ error: "RETURN_QUANTITY_EXCEEDS_PURCHASE" }, 422);

    const { data: existing, error: existingError } = await admin.from("order_return_requests")
      .select("id")
      .eq("order_item_id", itemId)
      .not("request_status", "in", '("seller_rejected","rejected","refunded","closed","cancelled")')
      .limit(1);
    if (existingError) return json({ error: "AFTER_SALES_QUERY_FAILED" }, 500);
    if (existing && existing.length > 0) return json({ error: "ACTIVE_REQUEST_EXISTS" }, 409);

    const amount = Number(item.unit_price) * quantity;
    const { data: created, error: createError } = await admin.from("order_return_requests")
      .insert({
        order_id: order.id,
        order_item_id: item.id,
        customer_id: userId,
        seller_id: item.seller_id,
        requested_quantity: quantity,
        requested_amount: amount,
        currency: order.currency,
        reason_code: reason,
        reason_details: details || null,
        request_status: "submitted",
      })
      .select("id,request_number,request_status,requested_amount,currency")
      .single();
    if (createError) {
      if (createError.code === "23505") return json({ error: "ACTIVE_REQUEST_EXISTS" }, 409);
      console.error("After-sales request creation failed:", createError.message);
      return json({ error: "AFTER_SALES_CREATE_FAILED" }, 500);
    }
    return json({ request: created }, 201);
  }

  if (action === "seller_decide") {
    const requestId = typeof body.request_id === "string" ? body.request_id : "";
    const decision = body.decision === "accept" ? "seller_accepted" :
      body.decision === "reject" ? "seller_rejected" : "";
    const responseText = typeof body.seller_response === "string" ? body.seller_response.trim() : "";
    if (!requestId || !decision || responseText.length > 1000) return json({ error: "INVALID_SELLER_DECISION" }, 422);

    const { data: request, error: requestError } = await admin.from("order_return_requests")
      .select("id,seller_id,request_status")
      .eq("id", requestId)
      .maybeSingle();
    if (requestError || !request || request.seller_id !== userId) return json({ error: "RETURN_REQUEST_NOT_FOUND" }, 404);
    if (request.request_status !== "submitted") return json({ error: "RETURN_REQUEST_ALREADY_REVIEWED" }, 409);

    const { data: updated, error: updateError } = await admin.from("order_return_requests")
      .update({
        request_status: decision,
        seller_response: responseText || null,
        reviewed_at: new Date().toISOString(),
        updated_at: new Date().toISOString(),
      })
      .eq("id", requestId)
      .eq("seller_id", userId)
      .eq("request_status", "submitted")
      .select("id,request_number,request_status,seller_response,reviewed_at")
      .maybeSingle();
    if (updateError) {
      console.error("Seller after-sales decision failed:", updateError.message);
      return json({ error: "AFTER_SALES_UPDATE_FAILED" }, 500);
    }
    if (!updated) return json({ error: "RETURN_REQUEST_ALREADY_REVIEWED" }, 409);
    return json({ request: updated });
  }

  return json({ error: "UNKNOWN_ACTION" }, 400);
});
