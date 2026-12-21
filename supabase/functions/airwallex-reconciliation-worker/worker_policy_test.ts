import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { classifyApply, classifyPreview } from "./worker_policy.ts";

Deno.test("preview apply decision proceeds even when transaction and intent local statuses differ", () => {
  assertEquals(classifyPreview({
    local_status: "processing",
    payment_intent_local_status: "created",
    decision: { action: "apply", status: "succeeded" },
  }, true), { outcome: "completed", errorCode: null });
});

Deno.test("preview stale snapshot is retried", () => {
  assertEquals(classifyPreview({
    decision: { action: "noop", reason: "STALE_PROVIDER_SNAPSHOT" },
  }, true), { outcome: "retryable", errorCode: "STALE_PROVIDER_SNAPSHOT" });
});

Deno.test("preview manual-review decision is not auto-applied", () => {
  assertEquals(classifyPreview({
    decision: { action: "review", reason: "PROVIDER_SNAPSHOT_CONFLICTS_WITH_CAPTURE" },
  }, true), { outcome: "needs_review", errorCode: "PROVIDER_STATE_REQUIRES_REVIEW" });
});

Deno.test("preview transient provider failure is retried", () => {
  assertEquals(classifyPreview({ retryable: true }, false), {
    outcome: "retryable", errorCode: "RECONCILIATION_PREVIEW_RETRYABLE",
  });
});

Deno.test("preview unknown decisions fail closed", () => {
  assertEquals(classifyPreview({ decision: { action: "future" } }, true), {
    outcome: "needs_review", errorCode: "UNSUPPORTED_RECONCILIATION_DECISION",
  });
});

Deno.test("apply success completes the queue job", () => {
  assertEquals(classifyApply({ decision: { action: "applied" } }, true), {
    outcome: "completed", errorCode: null,
  });
});

Deno.test("apply already-captured no-op is idempotent", () => {
  assertEquals(classifyApply({ decision: { action: "noop", reason: "ALREADY_CAPTURED" } }, true), {
    outcome: "completed", errorCode: null,
  });
});

Deno.test("apply stale snapshot is retried", () => {
  assertEquals(classifyApply({ decision: { action: "noop", reason: "STALE_PROVIDER_SNAPSHOT" } }, true), {
    outcome: "retryable", errorCode: "STALE_PROVIDER_SNAPSHOT",
  });
});

Deno.test("apply conflict is routed to manual review", () => {
  assertEquals(classifyApply({ decision: { action: "review" } }, true), {
    outcome: "needs_review", errorCode: "PROVIDER_STATE_REQUIRES_REVIEW",
  });
});

Deno.test("apply retryable server error is retried", () => {
  assertEquals(classifyApply({ retryable: true }, false), {
    outcome: "retryable", errorCode: "RECONCILIATION_APPLY_RETRYABLE",
  });
});
