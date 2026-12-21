export function isProviderSnapshotFresh(input: {
  providerUpdatedAt: string | null;
  latestEventOccurredAt: string | null;
  latestEventExists: boolean;
  now?: number;
}): boolean {
  if (!input.providerUpdatedAt) return false;
  const snapshotTime = Date.parse(input.providerUpdatedAt);
  const now = input.now ?? Date.now();
  if (!Number.isFinite(snapshotTime) || !Number.isFinite(now)) return false;
  if (snapshotTime > now + 60_000) return false;

  if (!input.latestEventExists) return true;
  if (!input.latestEventOccurredAt) return false;

  const eventTime = Date.parse(input.latestEventOccurredAt);
  if (!Number.isFinite(eventTime)) return false;
  return snapshotTime >= eventTime;
}
