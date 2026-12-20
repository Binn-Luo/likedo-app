import { verifyWebhookSignature } from "./security.ts";

const secret = "unit-test-webhook-secret";

async function sign(timestamp: string, rawBody: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const digest = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(timestamp + rawBody),
  );
  return Array.from(new Uint8Array(digest))
    .map((value) => value.toString(16).padStart(2, "0"))
    .join("");
}

Deno.test("accepts a valid signature over the exact raw body", async () => {
  const now = Date.now();
  const timestamp = String(now);
  const body = '{"id":"evt_123","name":"payment_intent.succeeded"}';
  const signature = await sign(timestamp, body);
  if (!await verifyWebhookSignature(timestamp, body, signature, secret, now)) {
    throw new Error("valid webhook signature was rejected");
  }
});

Deno.test("rejects a body changed after signing", async () => {
  const now = Date.now();
  const timestamp = String(now);
  const signature = await sign(timestamp, '{"id":"evt_123"}');
  if (await verifyWebhookSignature(timestamp, '{"id":"evt_456"}', signature, secret, now)) {
    throw new Error("tampered raw body was accepted");
  }
});

Deno.test("rejects an expired timestamp", async () => {
  const now = Date.now();
  const timestamp = String(now - 5 * 60 * 1000 - 1);
  const body = '{"id":"evt_123"}';
  const signature = await sign(timestamp, body);
  if (await verifyWebhookSignature(timestamp, body, signature, secret, now)) {
    throw new Error("expired webhook timestamp was accepted");
  }
});

Deno.test("rejects malformed timestamps and signatures", async () => {
  const now = Date.now();
  const body = '{"id":"evt_123"}';
  if (await verifyWebhookSignature("not-a-timestamp", body, "0".repeat(64), secret, now)) {
    throw new Error("malformed timestamp was accepted");
  }
  if (await verifyWebhookSignature(String(now), body, "invalid", secret, now)) {
    throw new Error("malformed signature was accepted");
  }
});
