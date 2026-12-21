import { assertEquals, assertMatch, assertNotEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { sha256Fingerprint } from "./snapshot_fingerprint.ts";

Deno.test("snapshot fingerprint is a stable SHA-256 digest", async () => {
  const input = {
    paymentIntentId: "pi_123",
    amount: 25.5,
    currency: "USD",
    status: "SUCCEEDED",
    updatedAt: "2026-12-21T01:00:00.000Z",
  };
  const first = await sha256Fingerprint(input);
  const second = await sha256Fingerprint(input);
  assertEquals(first, second);
  assertMatch(first, /^[0-9a-f]{64}$/);
});

Deno.test("snapshot fingerprint changes when a reconciliation field changes", async () => {
  const base = {
    paymentIntentId: "pi_123",
    amount: 25.5,
    currency: "USD",
    status: "SUCCEEDED",
    updatedAt: "2026-12-21T01:00:00.000Z",
  };
  const changed = await sha256Fingerprint({ ...base, status: "PENDING" });
  assertNotEquals(await sha256Fingerprint(base), changed);
});
