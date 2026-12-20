const MAX_TIMESTAMP_SKEW_MS = 5 * 60 * 1000;

function constantTimeHexEqual(left: string, right: string): boolean {
  if (!/^[0-9a-f]{64}$/i.test(left) || !/^[0-9a-f]{64}$/i.test(right)) {
    return false;
  }
  let mismatch = 0;
  for (let index = 0; index < 64; index++) {
    mismatch |= left.toLowerCase().charCodeAt(index) ^ right.toLowerCase().charCodeAt(index);
  }
  return mismatch === 0;
}

export async function verifyWebhookSignature(
  timestamp: string,
  rawBody: string,
  signature: string,
  secret: string,
  nowMs = Date.now(),
): Promise<boolean> {
  if (!/^\\d{10,16}$/.test(timestamp) || !secret) return false;
  const timestampMs = Number(timestamp);
  if (!Number.isSafeInteger(timestampMs) ||
      Math.abs(nowMs - timestampMs) > MAX_TIMESTAMP_SKEW_MS) {
    return false;
  }

  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  // Airwallex signs the exact timestamp string followed by the untouched raw body.
  const digest = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(timestamp + rawBody),
  );
  const expected = Array.from(new Uint8Array(digest))
    .map((value) => value.toString(16).padStart(2, "0"))
    .join("");
  return constantTimeHexEqual(expected, signature);
}
