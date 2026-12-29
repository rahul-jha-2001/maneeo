import type { MeFlat, VisitOut } from "../api/types";

const mine = (visit: VisitOut, flat: MeFlat) => visit.flats.find((f) => f.flat_id === flat.id);

/** The guard is waiting and this person may still answer before the 5-minute deadline. */
export function needsAnswer(visit: VisitOut, flat: MeFlat, now: number): boolean {
  const row = mine(visit, flat);
  return (
    flat.approves_visitors &&
    row?.decision === "pending" &&
    (visit.status === "waiting" || visit.status === "approved" || visit.status === "inside") &&
    Boolean(visit.expires_at) &&
    now < Date.parse(visit.expires_at)
  );
}

/** All flats of this resident in the visit that still need an answer. */
export function pendingApproverFlats(visit: VisitOut, flats: MeFlat[], now: number): MeFlat[] {
  return flats.filter((flat) => needsAnswer(visit, flat, now));
}

/** The guard wrote down a phone answer; someone living there is asked whether that is right. */
export function needsCheck(visit: VisitOut, flat: MeFlat): boolean {
  const row = mine(visit, flat);
  return flat.lives_here && row?.decided_via === "phone_call" && row.resident_check === null;
}
