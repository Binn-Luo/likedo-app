export type JsonObject = Record<string, unknown>;
export type Outcome = "completed" | "retryable" | "needs_review";

export function classifyPreview(
  payload: JsonObject,
  httpOk: boolean,
): { outcome: Outcome; errorCode: string | null } {
  if (!httpOk) {
    return payload.retryable === true
      ? { outcome: "retryable", errorCode: "RECONCILIATION_PREVIEW_RETRYABLE" }
      : { outcome: "needs_review", errorCode: "RECONCILIATION_PREVIEW_REJECTED" };
  }
  const decision = payload.decision as JsonObject | undefined;
  const action = decision?.action;
  const reason = decision?.reason;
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

export function classifyApply(
  payload: JsonObject,
  httpOk: boolean,
): { outcome: Outcome; errorCode: string | null } {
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
