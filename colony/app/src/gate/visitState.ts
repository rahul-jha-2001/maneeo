import type { Decision, VisitKind, VisitOut } from "../api/types";

export type VisitStatus = VisitOut["status"];

export type LocalFlat = {
  flatId: string;
  label: string;
  decision: Decision;
  decidedBy: string | null;
};

export type LocalVisit = {
  id: string;
  kind: VisitKind;
  status: VisitStatus;
  visitorName: string | null;
  vehicle: string | null;
  company: string | null;
  partySize: number;
  arrivedAt: string;
  enteredAt: string | null;
  leftAt: string | null;
  /** While waiting: when the time for an answer in the app is over. */
  answerBy: string | null;
  flats: LocalFlat[];
};

export function fromServer(visit: VisitOut): LocalVisit {
  return {
    id: visit.id,
    kind: visit.kind,
    status: visit.status,
    visitorName: visit.visitor_name,
    vehicle: visit.vehicle_number,
    company: visit.company,
    partySize: visit.party_size,
    arrivedAt: visit.arrived_at,
    enteredAt: visit.entered_at,
    leftAt: visit.left_at,
    answerBy: visit.answer_by,
    flats: visit.flats.map((f) => ({
      flatId: f.flat_id,
      label: f.label,
      decision: f.decision,
      decidedBy: f.decided_by,
    })),
  };
}

const HOUR = 3600_000;

export function hasPendingAnswer(visit: LocalVisit): boolean {
  return visit.status === "waiting" && visit.flats.some((f) => f.decision === "pending");
}

export function gateLists(visits: LocalVisit[], now: number) {
  const byArrival = [...visits].sort((a, b) => a.arrivedAt.localeCompare(b.arrivedAt));
  const recent = (v: LocalVisit) => now - Date.parse(v.arrivedAt) < HOUR;
  return {
    waiting: byArrival.filter((v) => v.status === "waiting" && (hasPendingAnswer(v) || recent(v))),
    approved: byArrival.filter((v) => v.status === "approved" && recent(v)),
    inside: byArrival.filter((v) => v.status === "inside").reverse(),
    refused: byArrival.filter((v) => v.status === "refused" && recent(v)),
  };
}

/**
 * True when a resident answered in the app since the statuses in ``before`` were taken. An
 * answer the guard recorded from a phone call names no resident.
 */
export function answered(before: Map<string, VisitStatus>, visits: LocalVisit[]): boolean {
  return visits.some(
    (v) =>
      before.get(v.id) === "waiting" &&
      (v.status === "approved" || v.status === "refused") &&
      v.flats.some((f) => f.decidedBy !== null),
  );
}

export function pollDelay(visits: LocalVisit[], online: boolean, now: number): number {
  // Without internet nothing can be done, so notice quickly when it is back.
  if (!online) return 5000;
  const waiting = visits.some((v) => hasPendingAnswer(v) && now - Date.parse(v.arrivedAt) < HOUR);
  return waiting ? 3000 : 20000;
}
