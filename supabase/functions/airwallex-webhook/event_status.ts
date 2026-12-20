const PAYMENT_STATUS_BY_EVENT: Readonly<Record<string, string>> = {
  "payment_intent.requires_customer_action": "requires_action",
  "payment_intent.pending": "processing",
  "payment_intent.succeeded": "succeeded",
  "payment_intent.failed": "failed",
  "payment_intent.cancelled": "cancelled",
};

export function paymentStatusForEvent(eventName: string): string | null {
  return PAYMENT_STATUS_BY_EVENT[eventName] ?? null;
}
