const PAYMENT_ATTEMPT_STATUS_BY_EVENT: Readonly<Record<string, string>> = {
  "payment_attempt.received": "received",
  "payment_attempt.authentication_redirected": "authentication_redirected",
  "payment_attempt.pending_authorization": "pending_authorization",
  "payment_attempt.authorized": "authorized",
  "payment_attempt.capture_requested": "capture_requested",
  "payment_attempt.settled": "settled",
  "payment_attempt.paid": "paid",
  "payment_attempt.authentication_failed": "authentication_failed",
  "payment_attempt.authorization_failed": "authorization_failed",
  "payment_attempt.capture_failed": "capture_failed",
  "payment_attempt.failed_to_process": "failed_to_process",
  "payment_attempt.risk_declined": "risk_declined",
  "payment_attempt.cancelled": "cancelled",
  "payment_attempt.expired": "expired",
};

const STATUS_BY_PROVIDER_STATUS: Readonly<Record<string, string>> = {
  RECEIVED: "received",
  AUTHENTICATION_REDIRECTED: "authentication_redirected",
  PENDING_AUTHORIZATION: "pending_authorization",
  AUTHORIZED: "authorized",
  CAPTURE_REQUESTED: "capture_requested",
  SETTLED: "settled",
  PAID: "paid",
  CANCELLED: "cancelled",
  EXPIRED: "expired",
};

const STATUS_BY_FAILURE_CODE: Readonly<Record<string, string>> = {
  authentication_failed: "authentication_failed",
  authorization_failed: "authorization_failed",
  capture_failed: "capture_failed",
  fraud_rejected: "risk_declined",
  provider_unavailable: "failed_to_process",
  system_unavailable: "failed_to_process",
};

export function normalizeFailureCode(value: unknown): string | null {
  if (typeof value !== "string" || value.length === 0) return null;
  const normalized = value.toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "");
  return normalized.length > 0 ? normalized.slice(0, 80) : null;
}

export function paymentAttemptStatusForEvent(
  eventName: string,
  providerStatus?: unknown,
  failureCode?: unknown,
): string | null {
  const eventStatus = PAYMENT_ATTEMPT_STATUS_BY_EVENT[eventName];
  if (eventStatus) return eventStatus;

  if (eventName !== "payment_intent.payment_failed" &&
      eventName !== "payment_intent.requires_payment_method") {
    return null;
  }

  const normalizedStatus = typeof providerStatus === "string"
    ? providerStatus.toUpperCase()
    : "";
  if (normalizedStatus === "FAILED") {
    const code = normalizeFailureCode(failureCode);
    return code ? STATUS_BY_FAILURE_CODE[code] ?? "failed_to_process" : "failed_to_process";
  }
  return STATUS_BY_PROVIDER_STATUS[normalizedStatus] ?? null;
}
