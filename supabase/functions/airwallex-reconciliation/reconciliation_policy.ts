export type LocalPaymentStatus =
  | "created" | "requires_action" | "processing" | "succeeded"
  | "failed" | "cancelled" | "partially_refunded" | "refunded";

export type ProviderIntentStatus =
  | "REQUIRES_PAYMENT_METHOD" | "REQUIRES_CUSTOMER_ACTION" | "PENDING"
  | "SUCCEEDED" | "CANCELLED" | "UNKNOWN";

export type ReconciliationDecision =
  | { action: "apply"; status: "requires_action" | "processing" | "succeeded" | "cancelled" }
  | { action: "noop"; reason: string }
  | { action: "review"; reason: string };

const mapped: Record<string, "requires_action" | "processing" | "succeeded" | "cancelled"> = {
  REQUIRES_PAYMENT_METHOD: "requires_action",
  REQUIRES_CUSTOMER_ACTION: "requires_action",
  PENDING: "processing",
  SUCCEEDED: "succeeded",
  CANCELLED: "cancelled",
};

/**
 * Pure fail-closed policy for a server-fetched PaymentIntent snapshot.
 * Caller must independently verify provider identity, amount, currency,
 * local intent linkage, and snapshot freshness before applying this decision.
 */
export function decidePaymentIntentReconciliation(input: {
  localStatus: LocalPaymentStatus;
  providerStatus: ProviderIntentStatus | string;
  amountMatches: boolean;
  currencyMatches: boolean;
  snapshotIsFresh: boolean;
}): ReconciliationDecision {
  if (!input.amountMatches || !input.currencyMatches) {
    return { action: "review", reason: "AMOUNT_OR_CURRENCY_MISMATCH" };
  }
  if (!input.snapshotIsFresh) {
    return { action: "noop", reason: "STALE_PROVIDER_SNAPSHOT" };
  }
  if (["succeeded", "partially_refunded", "refunded"].includes(input.localStatus)) {
    if (input.providerStatus === "SUCCEEDED") return { action: "noop", reason: "ALREADY_CAPTURED" };
    return { action: "review", reason: "PROVIDER_SNAPSHOT_CONFLICTS_WITH_CAPTURE" };
  }
  if (["failed", "cancelled"].includes(input.localStatus)) {
    return { action: "review", reason: "LOCAL_TERMINAL_STATE_REQUIRES_MANUAL_REVIEW" };
  }
  const status = mapped[input.providerStatus];
  if (!status) return { action: "noop", reason: "UNKNOWN_OR_UNSUPPORTED_PROVIDER_STATUS" };
  if (input.localStatus === "processing" && status === "requires_action") {
    return { action: "noop", reason: "WOULD_REGRESS_LOCAL_STATE" };
  }
  return { action: "apply", status };
}
