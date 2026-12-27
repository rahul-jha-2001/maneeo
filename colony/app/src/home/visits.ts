import type { MeFlat, VisitOut } from "../api/types";

const HOUR = 3600_000;

const mine = (visit: VisitOut, flat: MeFlat) => visit.flats.find((f) => f.flat_id === flat.id);

/** The guard is waiting and this person may answer. */
export function needsAnswer(visit: VisitOut, flat: MeFlat, now: number): boolean {
  const row = mine(visit, flat);
  return (
    flat.approves_visitors &&
    !visit.entered_at &&
    !visit.left_at &&
    now - Date.parse(visit.arrived_at) < HOUR &&
    (row?.decision === "pending" || row?.decision === "no_response")
  );
}

/** The guard wrote down a phone answer; someone living there is asked whether that is right. */
export function needsCheck(visit: VisitOut, flat: MeFlat): boolean {
  const row = mine(visit, flat);
  return flat.lives_here && row?.decided_via === "phone_call" && row.resident_check === null;
}
