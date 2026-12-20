import {
  normalizeFailureCode,
  paymentAttemptStatusForEvent,
} from "./attempt_status.ts";

Deno.test("maps Airwallex PaymentAttempt webhook events", () => {
  const cases: Array<[string, string]> = [
    ["payment_attempt.received", "received"],
    ["payment_attempt.authentication_redirected", "authentication_redirected"],
    ["payment_attempt.pending_authorization", "pending_authorization"],
    ["payment_attempt.authorized", "authorized"],
    ["payment_attempt.capture_requested", "capture_requested"],
    ["payment_attempt.settled", "settled"],
    ["payment_attempt.paid", "paid"],
    ["payment_attempt.authentication_failed", "authentication_failed"],
    ["payment_attempt.authorization_failed", "authorization_failed"],
    ["payment_attempt.capture_failed", "capture_failed"],
    ["payment_attempt.failed_to_process", "failed_to_process"],
    ["payment_attempt.risk_declined", "risk_declined"],
    ["payment_attempt.cancelled", "cancelled"],
    ["payment_attempt.expired", "expired"],
  ];
  for (const [eventName, expected] of cases) {
    if (paymentAttemptStatusForEvent(eventName) !== expected) {
      throw new Error(`unexpected mapping for ${eventName}`);
    }
  }
});

Deno.test("maps failed latest attempts from PaymentIntent retry events", () => {
  if (paymentAttemptStatusForEvent(
    "payment_intent.payment_failed",
    "FAILED",
    "authorization_failed",
  ) !== "authorization_failed") {
    throw new Error("failed PaymentAttempt was not mapped");
  }
  if (paymentAttemptStatusForEvent(
    "payment_intent.requires_payment_method",
    "EXPIRED",
  ) !== "expired") {
    throw new Error("expired latest PaymentAttempt was not mapped");
  }
  if (paymentAttemptStatusForEvent(
    "payment_intent.requires_payment_method",
    undefined,
  ) !== null) {
    throw new Error("missing latest attempt must not fabricate an attempt state");
  }
});

Deno.test("normalizes failure codes and ignores unrelated events", () => {
  if (normalizeFailureCode("Fraud-Rejected!") !== "fraud_rejected") {
    throw new Error("failure code was not normalized");
  }
  if (paymentAttemptStatusForEvent("refund.succeeded") !== null) {
    throw new Error("unrelated event was mapped as a payment attempt");
  }
});
