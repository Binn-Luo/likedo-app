import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

type JsonObject = Record<string, unknown>;
type Outcome = "completed" | "retryable" | "needs_review";

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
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
function secureEquals(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}
async function readJson(response: Response): Promise<JsonObject> {
  try {
    const value: unknown = await response.json();
    return value && typeof value === "object" && !Array.isArray(value)
      ? value as JsonObject
      : {};
  } catch {
    return {};
  }
}
function classifyPreview(payload: JsonObject, httpOk: boolean): { outcome: Outcome; errorCode: string | null } {
  if (!httpOk) {
    return payload.retryable === true
      ? { outcome: "retryable", errorCode: "RECONCILIATION_PREVIEW_RETRYABLE" }
      : { outcome: "needs_review", errorCode: "RECONCILIATION_PREVIEW_REJECTED" };
  }
  const decision = payload.decision as JsonObject | undefined;
  const action = decision?.action;
  const reason = decision?.reason;
  if (action === "noop" && payload.local_status !== payload.payment_intent_local_status) {
    return { outcome: "needs_review", errorCode: "LOCAL_PAYMENT_INTENT_STATUS_DRIFT" };
  }
  if (action === "apply") return { outcome: "completed", errorCode: null };
  if (action === "review") return { outcome: "needs_review", errorCode: "PROVIDER_STATE_REQUIRES_REVIEW" };
  if (action === "noop" && reason === "STALE_PROVIDER_SNAPSHOT") {
    return { outcome: "retryable", errorCode: "STALE_PROVIDER_SNAPSHOT" };
  }
  if (action === "noop" && reason === "ALREADY_CAPTURED") {
    return { outcome: "completed", errorCode: null };
  }
  return { outcome: "needs_review", errorCode: "UNSUPPORTED_RECONCILIATION_DECISION" };
}
function classifyApply(payload: JsonObject, httpOk: boolean): { outcome: Outcome; errorCode: string | null } {
  if (!httpOk) {
    return payload.retryable === true
      ? { outcome: "retryable", errorCode: "RECONCILIATION_APPLY_RETRYABLE" }
      : { outcome: "needs_review", errorCode: "RECONCILIATION_APPLY_REJECTED" };
  }
  const decision = payload.decision as JsonObject | undefined;
  if (decision?.action === "applied" || (decision?.action === "noop" && decision.reason === "ALREADY_CAPTURED")) {
    return { outcome: "completed", errorCode: null };
  }
  if (decision?.action === "noop" && decision.reason === "STALE_PROVIDER_SNAPSHOT") {
    return { outcome: "retryable", errorCode: "STALE_PROVIDER_SNAPSHOT" };
  }
  if (decision?.action === "review") {
    return { outcome: "needs_review", errorCode: "PROVIDER_STATE_REQUIRES_REVIEW" };
  }
  return { outcome: "needs_review", errorCode: "UNSUPPORTED_APPLY_DECISION" };
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);
  if (Deno.env.get("AIRWALLEX_RECONCILIATION_WORKER_ENABLED") !== "true") {
    return json({ error: "RECONCILIATION_WORKER_DISABLED" }, 503);
  }
  if ((Deno.env.get("AIRWALLEX_ENVIRONMENT") ?? "sandbox").trim().toLowerCase() !== "sandbox") {
    return json({ error: "RECONCILIATION_WORKER_SANDBOX_ONLY" }, 503);
  }

  const serviceBearer = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
    (namedKey(Deno.env.get("SUPABASE_SECRET_KEYS"))?.startsWith("eyJ")
      ? namedKey(Deno.env.get("SUPABASE_SECRET_KEYS"))
      : undefined);
  const bearer = (req.headers.get("Authorization") ?? "").match(/^Bearer\s+(.+)$/i)?.[1] ?? "";
  if (!serviceBearer || !bearer || !secureEquals(serviceBearer, bearer)) {
    return json({ error: "SERVICE_AUTH_REQUIRED" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const adminKey = namedKey(Deno.env.get("SUPABASE_SECRET_KEYS")) ??
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !adminKey) return json({ error: "SERVER_CONFIGURATION_ERROR" }, 500);

  let requestedLimit = 3;
  try {
    const body = await req.json();
    if (body?.limit !== undefined) requestedLimit = Number(body.limit);
  } catch {
    // Empty body is accepted; the default batch size is deliberately small.
  }
  if (!Number.isInteger(requestedLimit) || requestedLimit < 1 || requestedLimit > 3) {
    return json({ error: "INVALID_WORKER_BATCH_SIZE" }, 400);
  }

  const admin = createClient(supabaseUrl, adminKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { error: scanError } = await admin.rpc(
    "enqueue_airwallex_reconciliation_candidates",
    { p_limit: 100 },
  );
  if (scanError) {
    console.error("Reconciliation candidate scan failed:", scanError.message);
    return json({ error: "RECONCILIATION_CANDIDATE_SCAN_FAILED" }, 503);
  }

  const workerId = crypto.randomUUID();
  const { data: jobs, error: claimError } = await admin.rpc(
    "claim_airwallex_reconciliation_jobs",
    { p_worker_id: workerId, p_limit: requestedLimit, p_lease_seconds: 180 },
  );
  if (claimError || !Array.isArray(jobs)) {
    console.error("Reconciliation queue claim failed:", claimError?.message ?? "INVALID_CLAIM_RESULT");
    return json({ error: "RECONCILIATION_QUEUE_CLAIM_FAILED" }, 503);
  }

  let completed = 0;
  let retryable = 0;
  let needsReview = 0;
  const endpoint = `${supabaseUrl.replace(/\/$/, "")}/functions/v1/airwallex-reconciliation`;

  for (const job of jobs as Array<{ job_id: string; payment_transaction_id: string }>) {
    let result: { outcome: Outcome; errorCode: string | null };
    try {
      const previewResponse = await fetch(endpoint, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${serviceBearer}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          payment_transaction_id: job.payment_transaction_id,
          mode: "preview",
        }),
        signal: AbortSignal.timeout(25_000),
      });
      const preview = await readJson(previewResponse);
      result = classifyPreview(preview, previewResponse.ok);

      if (result.outcome === "completed" && result.errorCode === null &&
          (preview.decision as JsonObject | undefined)?.action === "apply") {
        const applyResponse = await fetch(endpoint, {
          method: "POST",
          headers: {
            Authorization: `Bearer ${serviceBearer}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            payment_transaction_id: job.payment_transaction_id,
            mode: "apply",
          }),
          signal: AbortSignal.timeout(25_000),
        });
        const applied = await readJson(applyResponse);
        result = classifyApply(applied, applyResponse.ok);
      }
    } catch {
      result = { outcome: "retryable", errorCode: "RECONCILIATION_WORKER_NETWORK_FAILURE" };
    }

    const { error: finishError } = await admin.rpc(
      "finish_airwallex_reconciliation_job",
      {
        p_job_id: job.job_id,
        p_worker_id: workerId,
        p_outcome: result.outcome,
        p_error_code: result.errorCode,
      },
    );
    if (finishError) {
      // The lease will expire and the queue will safely retry this job.
      console.error("Reconciliation queue finish failed:", finishError.message);
      continue;
    }
    if (result.outcome === "completed") completed++;
    else if (result.outcome === "retryable") retryable++;
    else needsReview++;
  }

  return json({
    claimed: jobs.length,
    completed,
    retryable,
    needs_review: needsReview,
  });
});
