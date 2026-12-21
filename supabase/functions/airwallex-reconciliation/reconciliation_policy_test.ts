import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { decidePaymentIntentReconciliation as decide } from "./reconciliation_policy.ts";

const base = {
  localStatus: "processing" as const,
  providerStatus: "SUCCEEDED",
  amountMatches: true,
  currencyMatches: true,
  snapshotIsFresh: true,
};

Deno.test("fresh verified success can advance a processing payment", () => {
  assertEquals(decide(base), { action: "apply", status: "succeeded" });
});
Deno.test("amount or currency mismatch is quarantined for review", () => {
  assertEquals(decide({ ...base, amountMatches: false }), {
    action: "review", reason: "AMOUNT_OR_CURRENCY_MISMATCH",
  });
});
Deno.test("stale provider snapshot never changes local state", () => {
  assertEquals(decide({ ...base, snapshotIsFresh: false }), {
    action: "noop", reason: "STALE_PROVIDER_SNAPSHOT",
  });
});
Deno.test("provider failure cannot downgrade an already captured payment", () => {
  assertEquals(decide({
    ...base, localStatus: "succeeded", providerStatus: "CANCELLED",
  }), { action: "review", reason: "PROVIDER_SNAPSHOT_CONFLICTS_WITH_CAPTURE" });
});
Deno.test("captured payment with provider success is idempotent", () => {
  assertEquals(decide({ ...base, localStatus: "succeeded" }), {
    action: "noop", reason: "ALREADY_CAPTURED",
  });
});
Deno.test("processing cannot regress to requires action", () => {
  assertEquals(decide({
    ...base, providerStatus: "REQUIRES_CUSTOMER_ACTION",
  }), { action: "noop", reason: "WOULD_REGRESS_LOCAL_STATE" });
});
Deno.test("unknown provider states fail closed", () => {
  assertEquals(decide({ ...base, providerStatus: "FUTURE_STATE" }), {
    action: "noop", reason: "UNKNOWN_OR_UNSUPPORTED_PROVIDER_STATUS",
  });
});
Deno.test("failed and cancelled local states require manual review", () => {
  assertEquals(decide({ ...base, localStatus: "failed" }), {
    action: "review", reason: "LOCAL_TERMINAL_STATE_REQUIRES_MANUAL_REVIEW",
  });
});
