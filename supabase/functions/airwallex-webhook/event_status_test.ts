import { paymentStatusForEvent } from "./event_status.ts";

Deno.test("maps all supported PaymentIntent events to ledger states", () => {
  const cases: Array<[string, string]> = [
    ["payment_intent.requires_customer_action", "requires_action"],
    ["payment_intent.pending", "processing"],
    ["payment_intent.succeeded", "succeeded"],
    ["payment_intent.failed", "failed"],
    ["payment_intent.cancelled", "cancelled"],
  ];
  for (const [eventName, expected] of cases) {
    if (paymentStatusForEvent(eventName) !== expected) {
      throw new Error(`unexpected mapping for ${eventName}`);
    }
  }
});

Deno.test("does not mutate state for unknown provider event types", () => {
  if (paymentStatusForEvent("payment_intent.unknown") !== null ||
      paymentStatusForEvent("refund.succeeded") !== null) {
    throw new Error("unknown event type was mapped into a payment state");
  }
});
