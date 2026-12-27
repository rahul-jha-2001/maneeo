/** Server clock minus phone clock, so countdowns do not depend on a wrong phone clock. */
export function clockOffset(serverTime: string, phoneNow: number): number {
  return Date.parse(serverTime) - phoneNow;
}

export function secondsLeft(
  visit: { answerBy: string | null; arrivedAt: string },
  responseSeconds: number,
  offsetMs: number,
  phoneNow: number,
): number {
  // answerBy is server time; arrivedAt of an entry not yet read back is phone time.
  const left = visit.answerBy
    ? Date.parse(visit.answerBy) - (phoneNow + offsetMs)
    : Date.parse(visit.arrivedAt) + responseSeconds * 1000 - phoneNow;
  return Math.max(0, Math.min(responseSeconds, Math.ceil(left / 1000)));
}

export function formatCountdown(seconds: number): string {
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
}
