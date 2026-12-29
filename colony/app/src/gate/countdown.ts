/** Whole seconds remaining until ``expiresAt`` (server time), never below zero. */
export function secondsLeft(expiresAt: string | null, offsetMs: number, phoneNow: number): number {
  if (!expiresAt) return 0;
  return Math.max(0, Math.ceil((Date.parse(expiresAt) - (phoneNow + offsetMs)) / 1000));
}

export function formatCountdown(seconds: number): string {
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
}

export function countdownParts(seconds: number): { minutes: number; seconds: number } {
  const safe = Math.max(0, Math.floor(seconds));
  return { minutes: Math.floor(safe / 60), seconds: safe % 60 };
}

/** Whole minutes a visitor has been inside, using server clock offset. */
export function minutesInside(
  enteredAt: string | null,
  arrivedAt: string,
  offsetMs: number,
  phoneNow: number,
): number {
  const since = Date.parse(enteredAt ?? arrivedAt);
  return Math.max(0, Math.floor((phoneNow + offsetMs - since) / 60_000));
}

export function formatDurationParts(totalMinutes: number): { hours: number; minutes: number } {
  const safe = Math.max(0, Math.floor(totalMinutes));
  return { hours: Math.floor(safe / 60), minutes: safe % 60 };
}
