import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { isProviderSnapshotFresh } from "./reconciliation_snapshot.ts";

const now = Date.parse("2026-12-21T00:00:00.000Z");

Deno.test("snapshot newer than latest webhook event is fresh", () => {
  assertEquals(isProviderSnapshotFresh({
    providerUpdatedAt: "2026-12-20T23:59:59.000Z",
    latestEventOccurredAt: "2026-12-20T23:59:58.000Z",
    latestEventExists: true,
    now,
  }), true);
});

Deno.test("snapshot older than latest webhook event is stale", () => {
  assertEquals(isProviderSnapshotFresh({
    providerUpdatedAt: "2026-12-20T23:59:57.000Z",
    latestEventOccurredAt: "2026-12-20T23:59:58.000Z",
    latestEventExists: true,
    now,
  }), false);
});

Deno.test("missing provider update time fails closed", () => {
  assertEquals(isProviderSnapshotFresh({
    providerUpdatedAt: null,
    latestEventOccurredAt: null,
    latestEventExists: false,
    now,
  }), false);
});

Deno.test("an event without provider occurrence time fails closed", () => {
  assertEquals(isProviderSnapshotFresh({
    providerUpdatedAt: "2026-12-20T23:59:59.000Z",
    latestEventOccurredAt: null,
    latestEventExists: true,
    now,
  }), false);
});

Deno.test("provider timestamp too far in the future fails closed", () => {
  assertEquals(isProviderSnapshotFresh({
    providerUpdatedAt: "2026-12-21T00:02:00.000Z",
    latestEventOccurredAt: null,
    latestEventExists: false,
    now,
  }), false);
});
