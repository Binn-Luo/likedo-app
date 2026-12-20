const PAYMENT_STATUS_BY_EVENT: Readonly<Record<string, string>> = {
  "payment_intent.requires_customer_action": "requires_action",
  "payment_intent.pending": "processing",
  "payment_intent.succeeded": "succeeded",
  "payment_intent.cancelled": "cancelled",
};

// payment_intent.payment_failed reports a failed PaymentAttempt, not a terminal
// PaymentIntent state. Airwallex may move the intent back to
// REQUIRES_PAYMENT_METHOD so the customer can retry. Until LikeDo models
// PaymentAttempt separately, acknowledge that event without changing the
// authoritative payment transaction state.
export function paymentStatusForEvent(eventName: string): string | null {
  return PAYMENT_STATUS_BY_EVENT[eventName] ?? null;
}
