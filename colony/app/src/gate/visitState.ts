import type { GateFlat, VisitFlat, VisitOut, VisitStatus } from "../api/types";

export type EffectiveStatus = VisitStatus;

/** A refusal stays in the guard's list this long, then only in the register. */
const REFUSED_SHOWN = 15 * 60_000;

export function effectiveStatus(visit: VisitOut, serverNow: number): EffectiveStatus {
  if (visit.status === "waiting" && serverNow >= Date.parse(visit.expires_at)) return "expired";
  return visit.status;
}

const isUnanswered = (flat: VisitFlat) => flat.decision === "pending" || flat.decision === "no_response";

export function canCallFlat(
  visit: VisitOut,
  flat: VisitFlat,
  gateFlat: GateFlat | undefined,
  serverNow: number,
): boolean {
  if (!isUnanswered(flat)) return false;
  const status = effectiveStatus(visit, serverNow);
  if (status !== "waiting" && status !== "expired") return false;
  if (status === "expired") return true;
  if (gateFlat?.can_ask_in_app === false) return true;
  return visit.call_from !== null && serverNow >= Date.parse(visit.call_from);
}

export function canCallVisit(
  visit: VisitOut,
  flatsById: Map<string, GateFlat>,
  serverNow: number,
): boolean {
  return visit.flats.some((flat) => canCallFlat(visit, flat, flatsById.get(flat.flat_id), serverNow));
}

/** Asking again only helps when someone who has not answered can see it in the app. */
export function canAskVisitAgain(
  visit: VisitOut,
  flatsById: Map<string, GateFlat>,
  serverNow: number,
): boolean {
  return (
    effectiveStatus(visit, serverNow) === "expired" &&
    visit.flats.some((flat) => isUnanswered(flat) && flatsById.get(flat.flat_id)?.can_ask_in_app !== false)
  );
}

function refusedAt(visit: VisitOut): number {
  const times = visit.flats
    .map((f) => (f.decided_at ? Date.parse(f.decided_at) : 0))
    .filter((n) => n > 0);
  return times.length ? Math.max(...times) : Date.parse(visit.arrived_at);
}

const WAITING_RANK: Record<EffectiveStatus, number> = {
  // Answers first: the visitor is standing there and the guard can act now.
  approved: 0,
  refused: 1,
  waiting: 2,
  expired: 3,
  inside: 9,
  left: 9,
  turned_away: 9,
};

export function gateLists(visits: VisitOut[], serverNow: number): {
  waiting: VisitOut[];
  inside: VisitOut[];
} {
  const waiting: { visit: VisitOut; status: EffectiveStatus }[] = [];
  const inside: VisitOut[] = [];

  for (const visit of visits) {
    const status = effectiveStatus(visit, serverNow);
    if (status === "inside") {
      inside.push(visit);
    } else if (
      status === "approved" ||
      status === "waiting" ||
      status === "expired" ||
      (status === "refused" && serverNow - refusedAt(visit) < REFUSED_SHOWN)
    ) {
      waiting.push({ visit, status });
    }
  }

  waiting.sort((a, b) => {
    const rank = WAITING_RANK[a.status] - WAITING_RANK[b.status];
    if (rank !== 0) return rank;
    if (a.status === "approved") return Date.parse(a.visit.arrived_at) - Date.parse(b.visit.arrived_at);
    if (a.status === "waiting") return Date.parse(a.visit.expires_at) - Date.parse(b.visit.expires_at);
    if (a.status === "expired") return Date.parse(b.visit.expires_at) - Date.parse(a.visit.expires_at);
    return refusedAt(b.visit) - refusedAt(a.visit);
  });

  // Longest inside first.
  inside.sort(
    (a, b) =>
      Date.parse(a.entered_at ?? a.arrived_at) - Date.parse(b.entered_at ?? b.arrived_at),
  );

  return { waiting: waiting.map((item) => item.visit), inside };
}

const plain = (s: string) => s.toLowerCase().replace(/[^\p{L}\p{M}\p{N}]/gu, "");

export function filterInside(visits: VisitOut[], query: string): VisitOut[] {
  const wanted = plain(query);
  if (!wanted) return visits;
  return visits.filter(
    (v) =>
      v.flats.some((f) => plain(f.label).includes(wanted)) ||
      (v.visitor_name ? plain(v.visitor_name).includes(wanted) : false) ||
      (v.company ? plain(v.company).includes(wanted) : false) ||
      (v.vehicle_number ? plain(v.vehicle_number).includes(wanted) : false),
  );
}

/**
 * Visits where a resident answered in the app since ``before`` was recorded.
 * Answers recorded from a phone call do not vibrate or announce again.
 */
export function answeredVisits(
  before: Map<string, EffectiveStatus>,
  visits: VisitOut[],
): VisitOut[] {
  return visits.filter((v) => {
    const prev = before.get(v.id);
    return (
      (prev === "waiting" || prev === "expired") &&
      (v.status === "approved" || v.status === "refused") &&
      v.flats.some((f) => f.decided_via === "app" || f.decided_by !== null)
    );
  });
}

export function answered(before: Map<string, EffectiveStatus>, visits: VisitOut[]): boolean {
  return answeredVisits(before, visits).length > 0;
}
