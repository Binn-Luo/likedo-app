export type RefundLocalStatus =
  | "requested"
  | "approved"
  | "processing"
  | "succeeded"
  | "failed"
  | "rejected"
  | "needs_review";

export type AirwallexRefundStatus =
  | "RECEIVED"
  | "ACCEPTED"
  | "SETTLED"
  | "FAILED";

export type RefundEventName =
  | "refund.received"
  | "refund.accepted"
  | "refund.settled"
  | "refund.failed";

export type RefundDecision =
  | { action: "apply"; localStatus: "processing" | "succeeded" | "failed"; reason: string }
  | { action: "duplicate"; localStatus: RefundLocalStatus; reason: string }
  | { action: "ignore"; localStatus: RefundLocalStatus; reason: string }
  | { action: "needs_review"; localStatus: "needs_review"; reason: string };

const EVENT_STATUS: Readonly<Record<RefundEventName, AirwallexRefundStatus>> = {
  "refund.received": "RECEIVED",
  "refund.accepted": "ACCEPTED",
  "refund.settled": "SETTLED",
  "refund.failed": "FAILED",
};

export function airwallexRefundStatusForEvent(
  eventName: string,
): AirwallexRefundStatus | null {
  return Object.prototype.hasOwnProperty.call(EVENT_STATUS, eventName)
    ? EVENT_STATUS[eventName as RefundEventName]
    : null;
}

export function canStartRefundExecution(input: {
  enabled: boolean;
  localStatus: RefundLocalStatus;
  approvedAt: string | null;
  providerRefundId: string | null;
  idempotencyKey: string;
}): boolean {
  if (!input.enabled || input.localStatus !== "approved") return false;
  if (!input.approvedAt || Number.isNaN(Date.parse(input.approvedAt))) return false;
  if (input.providerRefundId?.trim()) return false;
  return input.idempotencyKey.trim().length >= 8;
}

function providerTarget(status: AirwallexRefundStatus): "processing" | "succeeded" | "failed" {
  switch (status) {
    case "RECEIVED":
    case "ACCEPTED":
      return "processing";
    case "SETTLED":
      return "succeeded";
    case "FAILED":
      return "failed";
  }
}

export function decideRefundWebhookTransition(input: {
  localStatus: RefundLocalStatus;
  providerStatus: AirwallexRefundStatus;
  providerOccurredAt: string;
  lastProviderOccurredAt: string | null;
}): RefundDecision {
  const occurredAt = Date.parse(input.providerOccurredAt);
  if (Number.isNaN(occurredAt)) {
    return { action: "needs_review", localStatus: "needs_review", reason: "INVALID_PROVIDER_TIMESTAMP" };
  }

  if (input.lastProviderOccurredAt) {
    const lastOccurredAt = Date.parse(input.lastProviderOccurredAt);
    if (Number.isNaN(lastOccurredAt)) {
      return { action: "needs_review", localStatus: "needs_review", reason: "INVALID_STORED_PROVIDER_TIMESTAMP" };
    }
    if (occurredAt < lastOccurredAt) {
      return { action: "ignore", localStatus: input.localStatus, reason: "STALE_PROVIDER_EVENT" };
    }
  }

  if (input.localStatus === "requested" || input.localStatus === "rejected" ||
      input.localStatus === "needs_review") {
    return { action: "needs_review", localStatus: "needs_review", reason: "PROVIDER_EVENT_WITHOUT_APPROVED_REFUND" };
  }

  const target = providerTarget(input.providerStatus);
  if (input.localStatus === target) {
    return { action: "duplicate", localStatus: input.localStatus, reason: "REFUND_STATE_ALREADY_APPLIED" };
  }

  if (input.localStatus === "succeeded" || input.localStatus === "failed") {
    return {
      action: "needs_review",
      localStatus: "needs_review",
      reason: "CONFLICTING_TERMINAL_PROVIDER_STATE",
    };
  }

  return { action: "apply", localStatus: target, reason: "VERIFIED_PROVIDER_REFUND_EVENT" };
}
