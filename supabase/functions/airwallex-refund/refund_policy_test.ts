import {
  airwallexRefundStatusForEvent,
  canStartRefundExecution,
  decideRefundWebhookTransition,
} from "./refund_policy.ts";

Deno.test("maps only the four documented refund webhook event names", () => {
  assertEquals(airwallexRefundStatusForEvent("refund.received"), "RECEIVED");
  assertEquals(airwallexRefundStatusForEvent("refund.accepted"), "ACCEPTED");
  assertEquals(airwallexRefundStatusForEvent("refund.settled"), "SETTLED");
  assertEquals(airwallexRefundStatusForEvent("refund.failed"), "FAILED");
  assertEquals(airwallexRefundStatusForEvent("payment_intent.succeeded"), null);
  assertEquals(airwallexRefundStatusForEvent("refund.unknown"), null);
});

Deno.test("execution is disabled unless approved and explicitly enabled", () => {
  const base = {
    enabled: true,
    localStatus: "approved" as const,
    approvedAt: "2026-12-21T10:00:00.000Z",
    providerRefundId: null,
    idempotencyKey: "refund-request-123",
  };
  assertEquals(canStartRefundExecution(base), true);
  assertEquals(canStartRefundExecution({ ...base, enabled: false }), false);
  assertEquals(canStartRefundExecution({ ...base, localStatus: "requested" }), false);
  assertEquals(canStartRefundExecution({ ...base, approvedAt: null }), false);
  assertEquals(canStartRefundExecution({ ...base, approvedAt: "not-a-date" }), false);
  assertEquals(canStartRefundExecution({ ...base, providerRefundId: "re_123" }), false);
  assertEquals(canStartRefundExecution({ ...base, idempotencyKey: "short" }), false);
});

Deno.test("received and accepted remain processing, not succeeded", () => {
  for (const providerStatus of ["RECEIVED", "ACCEPTED"] as const) {
    assertEquals(decideRefundWebhookTransition({
      localStatus: "approved",
      providerStatus,
      providerOccurredAt: "2026-12-21T10:00:00.000Z",
      lastProviderOccurredAt: null,
    }), {
      action: "apply",
      localStatus: "processing",
      reason: "VERIFIED_PROVIDER_REFUND_EVENT",
    });
  }
});

Deno.test("only settled maps to succeeded", () => {
  assertEquals(decideRefundWebhookTransition({
    localStatus: "processing",
    providerStatus: "SETTLED",
    providerOccurredAt: "2026-12-21T10:00:00.000Z",
    lastProviderOccurredAt: null,
  }), {
    action: "apply",
    localStatus: "succeeded",
    reason: "VERIFIED_PROVIDER_REFUND_EVENT",
  });
});

Deno.test("failed provider refund maps to failed", () => {
  assertEquals(decideRefundWebhookTransition({
    localStatus: "processing",
    providerStatus: "FAILED",
    providerOccurredAt: "2026-12-21T10:00:00.000Z",
    lastProviderOccurredAt: null,
  }), {
    action: "apply",
    localStatus: "failed",
    reason: "VERIFIED_PROVIDER_REFUND_EVENT",
  });
});

Deno.test("duplicate provider state is idempotent", () => {
  assertEquals(decideRefundWebhookTransition({
    localStatus: "processing",
    providerStatus: "ACCEPTED",
    providerOccurredAt: "2026-12-21T10:00:00.000Z",
    lastProviderOccurredAt: "2026-12-21T09:00:00.000Z",
  }), {
    action: "duplicate",
    localStatus: "processing",
    reason: "REFUND_STATE_ALREADY_APPLIED",
  });
});

Deno.test("stale provider event cannot regress a newer state", () => {
  assertEquals(decideRefundWebhookTransition({
    localStatus: "succeeded",
    providerStatus: "ACCEPTED",
    providerOccurredAt: "2026-12-21T09:00:00.000Z",
    lastProviderOccurredAt: "2026-12-21T10:00:00.000Z",
  }), {
    action: "ignore",
    localStatus: "succeeded",
    reason: "STALE_PROVIDER_EVENT",
  });
});

Deno.test("provider event before approval routes to manual review", () => {
  assertEquals(decideRefundWebhookTransition({
    localStatus: "requested",
    providerStatus: "RECEIVED",
    providerOccurredAt: "2026-12-21T10:00:00.000Z",
    lastProviderOccurredAt: null,
  }), {
    action: "needs_review",
    localStatus: "needs_review",
    reason: "PROVIDER_EVENT_WITHOUT_APPROVED_REFUND",
  });
});

Deno.test("conflicting terminal provider state routes to manual review", () => {
  assertEquals(decideRefundWebhookTransition({
    localStatus: "succeeded",
    providerStatus: "FAILED",
    providerOccurredAt: "2026-12-21T11:00:00.000Z",
    lastProviderOccurredAt: "2026-12-21T10:00:00.000Z",
  }), {
    action: "needs_review",
    localStatus: "needs_review",
    reason: "CONFLICTING_TERMINAL_PROVIDER_STATE",
  });
});

Deno.test("invalid timestamps fail closed", () => {
  assertEquals(decideRefundWebhookTransition({
    localStatus: "processing",
    providerStatus: "SETTLED",
    providerOccurredAt: "invalid",
    lastProviderOccurredAt: null,
  }), {
    action: "needs_review",
    localStatus: "needs_review",
    reason: "INVALID_PROVIDER_TIMESTAMP",
  });
});

function assertEquals<T>(actual: T, expected: T): void {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(`Expected ${JSON.stringify(expected)}, received ${JSON.stringify(actual)}`);
  }
}
