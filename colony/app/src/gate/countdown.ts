/** Server clock minus phone clock, so countdowns do not depend on a wrong phone clock. */
export function clockOffset(serverTime: string, phoneNow: number): number {
  return Date.parse(serverTime) - phoneNow;
}

/** How long the guard still waits for an answer in the app. ``answerBy`` is server time. */
export function secondsLeft(answerBy: string | null, offsetMs: number, phoneNow: number): number {
  if (!answerBy) return 0;
  return Math.max(0, Math.ceil((Date.parse(answerBy) - (phoneNow + offsetMs)) / 1000));
}

export function formatCountdown(seconds: number): string {
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
}
