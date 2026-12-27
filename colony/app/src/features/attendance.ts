import type { AttendanceRow } from "../api/types";

const INDIA_OFFSET = 5.5 * 3600_000; // India has no summer time

/** The society's calendar day, as YYYY-MM-DD, whatever zone the phone is in. */
export const indiaDay = (now: number) => new Date(now + INDIA_OFFSET).toISOString().slice(0, 10);

export type Tap = "came" | "left" | "undo";

/** The server replaces the whole row, so what is already there is sent again. */
export function attendanceBody(row: AttendanceRow, tap: Tap, now: string) {
  const { came_at, left_at, note } = row;
  if (tap === "came") return { came_at: now, left_at, note };
  if (tap === "left") return { came_at, left_at: now, note };
  // Undo takes back the last tap only.
  return left_at ? { came_at, left_at: null, note } : { came_at: null, left_at: null, note };
}
