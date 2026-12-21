export async function sha256Fingerprint(value: {
  paymentIntentId: string;
  amount: number;
  currency: string;
  status: string;
  updatedAt: string;
}): Promise<string> {
  const canonical = JSON.stringify({
    payment_intent_id: value.paymentIntentId,
    amount: value.amount,
    currency: value.currency,
    status: value.status,
    updated_at: value.updatedAt,
  });
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(canonical),
  );
  return Array.from(new Uint8Array(digest), (byte) =>
    byte.toString(16).padStart(2, "0")
  ).join("");
}
