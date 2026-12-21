import { parseRefundWebhookEvent } from "./refund_webhook.ts";

function event(overrides: Record<string, unknown> = {}) {
  return {
    id: "evt_refund_001",
    name: "refund.accepted",
    created_at: "2026-12-21T10:00:00+0000",
    data: {
      object: {
        id: "rfd_123",
        payment_intent_id: "int_123",
        amount: 21.49,
        currency: "usd",
        status: "ACCEPTED",
      },
    },
    ...overrides,
  };
}

Deno.test("parses an official-shaped refund event and normalizes currency", () => {
  const result = parseRefundWebhookEvent(event());
  assert(result.ok);
  if (!result.ok) return;
  assertEquals(result.value.refundId, "rfd_123");
  assertEquals(result.value.paymentIntentId, "int_123");
  assertEquals(result.value.currency, "USD");
  assertEquals(result.value.providerStatus, "ACCEPTED");
  assertEquals(result.value.occurredAt, "2026-12-21T10:00:00.000Z");
});

Deno.test("rejects unknown event names", () => {
  const result = parseRefundWebhookEvent(event({ name: "refund.created" }));
  assertEquals(result, { ok: false, reason: "UNSUPPORTED_EVENT_IDENTITY" });
});

Deno.test("rejects missing refund and PaymentIntent references", () => {
  const missingRefund = event({
    data: { object: { payment_intent_id: "int_123", amount: 10, currency: "USD", status: "ACCEPTED" } },
  });
  assertEquals(parseRefundWebhookEvent(missingRefund), {
    ok: false,
    reason: "REFUND_REFERENCE_INVALID",
  });
  const missingIntent = event({
    data: { object: { id: "rfd_123", amount: 10, currency: "USD", status: "ACCEPTED" } },
  });
  assertEquals(parseRefundWebhookEvent(missingIntent), {
    ok: false,
    reason: "REFUND_REFERENCE_INVALID",
  });
});

Deno.test("rejects invalid amounts and currencies", () => {
  for (const object of [
    { id: "rfd_123", payment_intent_id: "int_123", amount: 0, currency: "USD", status: "ACCEPTED" },
    { id: "rfd_123", payment_intent_id: "int_123", amount: 10, currency: "US", status: "ACCEPTED" },
    { id: "rfd_123", payment_intent_id: "int_123", amount: Number.NaN, currency: "USD", status: "ACCEPTED" },
  ]) {
    assertEquals(parseRefundWebhookEvent({
      ...event(),
      data: { object },
    }), { ok: false, reason: "REFUND_MONEY_INVALID" });
  }
});

Deno.test("rejects a mismatch between event name and refund object status", () => {
  assertEquals(parseRefundWebhookEvent(event({
    data: { object: {
      id: "rfd_123",
      payment_intent_id: "int_123",
      amount: 21.49,
      currency: "USD",
      status: "SETTLED",
    } },
  })), { ok: false, reason: "REFUND_EVENT_STATUS_MISMATCH" });
});

Deno.test("rejects timestamps without an explicit ISO 8601 timezone", () => {
  assertEquals(parseRefundWebhookEvent(event({ created_at: "2026-12-21T10:00:00" })), {
    ok: false,
    reason: "REFUND_TIMESTAMP_INVALID",
  });
  assertEquals(parseRefundWebhookEvent(event({ created_at: "not-a-date" })), {
    ok: false,
    reason: "REFUND_TIMESTAMP_INVALID",
  });
});

Deno.test("rejects malformed event envelopes", () => {
  assertEquals(parseRefundWebhookEvent([]), {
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
