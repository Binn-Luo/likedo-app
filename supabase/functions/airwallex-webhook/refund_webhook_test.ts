import { parseVerifiedRefundWebhookEvent } from "./refund_webhook.ts";

function event(overrides: Record<string, unknown> = {}) {
  return {
    id: "evt_refund_001",
    name: "refund.accepted",
    created_at: "2026-12-21T10:00:00.000Z",
    data: {
      object: {
        id: "re_123",
        payment_intent_id: "pi_123",
        amount: 1250,
        currency: "usd",
      },
    },
    ...overrides,
  };
}

Deno.test("parses a supported refund event and normalizes currency", () => {
  const result = parseVerifiedRefundWebhookEvent(event());
  assert(result.ok);
  if (!result.ok) return;
  assertEquals(result.value.refundId, "re_123");
  assertEquals(result.value.paymentIntentId, "pi_123");
  assertEquals(result.value.currency, "USD");
  assertEquals(result.value.providerStatus, "ACCEPTED");
});

Deno.test("rejects unknown event names", () => {
  const result = parseVerifiedRefundWebhookEvent(event({ name: "refund.created" }));
  assertEquals(result, { ok: false, reason: "UNSUPPORTED_EVENT_IDENTITY" });
});

Deno.test("rejects missing refund and PaymentIntent references", () => {
  const missingRefund = event({
    data: { object: { payment_intent_id: "pi_123", amount: 10, currency: "USD" } },
  });
  assertEquals(parseVerifiedRefundWebhookEvent(missingRefund), {
    ok: false,
    reason: "REFUND_REFERENCE_INVALID",
  });
  const missingIntent = event({
    data: { object: { id: "re_123", amount: 10, currency: "USD" } },
  });
  assertEquals(parseVerifiedRefundWebhookEvent(missingIntent), {
    ok: false,
    reason: "REFUND_REFERENCE_INVALID",
  });
});

Deno.test("rejects invalid amounts and currencies", () => {
  for (const object of [
    { id: "re_123", payment_intent_id: "pi_123", amount: 0, currency: "USD" },
    { id: "re_123", payment_intent_id: "pi_123", amount: 10, currency: "US" },
    { id: "re_123", payment_intent_id: "pi_123", amount: Number.NaN, currency: "USD" },
  ]) {
    assertEquals(parseVerifiedRefundWebhookEvent({
      ...event(),
      data: { object },
    }), { ok: false, reason: "REFUND_MONEY_INVALID" });
  }
});

Deno.test("rejects invalid timestamps and malformed event envelopes", () => {
  assertEquals(parseVerifiedRefundWebhookEvent(event({ created_at: "invalid" })), {
    ok: false,
    reason: "REFUND_TIMESTAMP_INVALID",
  });
  assertEquals(parseVerifiedRefundWebhookEvent([]), {
    ok: false,
    reason: "INVALID_EVENT",
  });
});

function assert(condition: boolean): asserts condition {
  if (!condition) throw new Error("Assertion failed");
}

function assertEquals<T>(actual: T, expected: T): void {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(`Expected ${JSON.stringify(expected)}, received ${JSON.stringify(actual)}`);
  }
}
