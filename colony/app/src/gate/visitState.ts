import type { Decision, GateEventIn, VisitKind, VisitOut } from "../api/types";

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
  /** Set by the server; missing until the entry has been uploaded and read back. */
  answerBy: string | null;
  flats: LocalFlat[];
};

export class NotAllowed extends Error {
  constructor() {
    super("not_allowed_now");
  }
}

function statusOf(visit: LocalVisit): VisitStatus {
  if (visit.leftAt) return "left";
  if (visit.enteredAt) return "inside";
  if (visit.flats.some((f) => f.decision === "approved")) return "approved";
  if (visit.flats.length && visit.flats.every((f) => f.decision === "refused")) return "refused";
  return "waiting";
}

/** The visit as it is after this event. Throws NotAllowed when the step makes no sense. */
export function applyEvent(
  visit: LocalVisit | null,
  event: GateEventIn,
  labels: Record<string, string> = {},
): LocalVisit {
  if (event.kind === "arrived") {
    const v = event.visit;
    if (!v) throw new NotAllowed();
    if (visit) return visit;
    const approved = Boolean(v.pass_id || v.gate_code_id);
    const next: LocalVisit = {
      id: event.visit_id,
      kind: v.kind,
      status: "waiting",
      visitorName: v.visitor_name ?? null,
      vehicle: v.vehicle_number ?? null,
      company: v.company ?? null,
      partySize: v.party_size,
      arrivedAt: event.occurred_at,
      enteredAt: null,
      leftAt: null,
      answerBy: null,
      flats: v.flat_ids.map((flatId) => ({
        flatId,
        label: labels[flatId] ?? "",
        decision: approved ? "approved" : "pending",
        decidedBy: null,
      })),
    };
    return { ...next, status: statusOf(next) };
  }
  if (!visit) throw new NotAllowed();
  const next = { ...visit };
  if (event.kind === "entered") {
    if (visit.status !== "approved") throw new NotAllowed();
    next.enteredAt = event.occurred_at;
  } else if (event.kind === "left") {
    if (visit.status !== "inside") throw new NotAllowed();
    next.leftAt = event.occurred_at;
  } else {
    const flat = visit.flats.find((f) => f.flatId === event.flat_id);
    const open = flat?.decision === "pending" || flat?.decision === "no_response";
    if (!open || visit.leftAt) throw new NotAllowed();
    const decision: Decision = event.kind;
    next.flats = visit.flats.map((f) => (f === flat ? { ...f, decision } : f));
  }
  return { ...next, status: statusOf(next) };
}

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

/** The server's list with what the phone knows better: entries not sent yet and later steps. */
export function shiftList(saved: LocalVisit[], onPhone: LocalVisit[], since: string): LocalVisit[] {
  const local = new Map(onPhone.map((v) => [v.id, v]));
  const start = Date.parse(since);
  const all = new Map(saved.map((v) => [v.id, local.get(v.id) ?? v]));
  for (const v of onPhone)
    if ([v.arrivedAt, v.enteredAt, v.leftAt].some((at) => at && Date.parse(at) >= start)) all.set(v.id, v);
  return [...all.values()].sort((a, b) => Date.parse(b.arrivedAt) - Date.parse(a.arrivedAt));
}

/**
 * True when a resident answered in the app since the statuses in ``before`` were taken. What the
 * guard records from a phone call has no name until the server has it, and by then the visit is
 * no longer waiting.
 */
export function answered(before: Map<string, VisitStatus>, visits: LocalVisit[]): boolean {
  return visits.some(
    (v) =>
      before.get(v.id) === "waiting" &&
      (v.status === "approved" || v.status === "refused") &&
      v.flats.some((f) => f.decidedBy !== null),
  );
}

export function pollDelay(visits: LocalVisit[], now: number): number {
  const waiting = visits.some(
    (v) => hasPendingAnswer(v) && now - Date.parse(v.arrivedAt) < HOUR,
  );
  return waiting ? 3000 : 20000;
}
