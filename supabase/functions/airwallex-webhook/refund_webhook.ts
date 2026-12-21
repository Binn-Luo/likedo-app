import { airwallexRefundStatusForEvent, type AirwallexRefundStatus } from "../airwallex-refund/refund_policy.ts";

export type RefundWebhookObject = {
  eventId: string;
  eventName: string;
  refundId: string;
  paymentIntentId: string;
  amount: number;
  currency: string;
  providerStatus: AirwallexRefundStatus;
  occurredAt: string;
};

export type RefundWebhookParseResult =
  | { ok: true; value: RefundWebhookObject }
  | { ok: false; reason: string };

function record(value: unknown): Record<string, unknown> | null {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

const ISO8601_WITH_TIMEZONE =
  /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,9})?(?:Z|[+-]\d{2}:?\d{2})$/;

export function parseRefundWebhookEvent(
  input: unknown,
): RefundWebhookParseResult {
  const event = record(input);
  if (!event) return { ok: false, reason: "INVALID_EVENT" };

  const eventId = typeof event.id === "string" ? event.id : "";
  const eventName = typeof event.name === "string" ? event.name : "";
  const providerStatus = airwallexRefundStatusForEvent(eventName);
  if (!eventId || eventId.length > 255 || !providerStatus) {
    return { ok: false, reason: "UNSUPPORTED_EVENT_IDENTITY" };
  }

  const data = record(event.data);
  const object = record(data?.object);
  if (!object) return { ok: false, reason: "REFUND_OBJECT_MISSING" };

  const refundId = typeof object.id === "string" ? object.id : "";
  const paymentIntentId = typeof object.payment_intent_id === "string"
    ? object.payment_intent_id
    : "";
  const amount = typeof object.amount === "number" ? object.amount : Number.NaN;
  const currency = typeof object.currency === "string" ? object.currency.toUpperCase() : "";
  const objectStatus = typeof object.status === "string" ? object.status : "";
  const rawOccurredAt = typeof event.created_at === "string" ? event.created_at : "";
  const occurred = new Date(rawOccurredAt);

  if (!refundId || refundId.length > 255 || !paymentIntentId ||
      paymentIntentId.length > 255) {
    return { ok: false, reason: "REFUND_REFERENCE_INVALID" };
  }
  if (!Number.isFinite(amount) || amount <= 0 ||
      !/^[A-Z]{3}$/.test(currency)) {
    return { ok: false, reason: "REFUND_MONEY_INVALID" };
  }
  if (objectStatus !== providerStatus) {
    return { ok: false, reason: "REFUND_EVENT_STATUS_MISMATCH" };
  }
  if (!ISO8601_WITH_TIMEZONE.test(rawOccurredAt) ||
      rawOccurredAt.length > 80 || Number.isNaN(occurred.getTime())) {
    return { ok: false, reason: "REFUND_TIMESTAMP_INVALID" };
  }

  return {
    ok: true,
    value: {
      eventId,
      eventName,
      refundId,
      paymentIntentId,
      amount,
      currency,
      providerStatus,
      occurredAt: occurred.toISOString(),
    },
  };
}
