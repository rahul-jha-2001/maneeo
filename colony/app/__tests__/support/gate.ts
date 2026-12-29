import type { GateDesk, GateFlat, VisitOut } from "../../src/api/types";

export const START = Date.parse("2026-12-27T17:00:00Z");

export function gateFlat(patch: Partial<GateFlat> = {}): GateFlat {
  return {
    id: "flat-1",
    label: "B-203",
    resident_names: ["Asha"],
    can_ask_in_app: true,
    ...patch,
  };
}

export function gateDesk(patch: Partial<GateDesk> = {}): GateDesk {
  return {
    server_time: new Date(START).toISOString(),
    shift: {
      id: "shift-1",
      gate_id: "gate-1",
      gate_name: "Main Gate",
      user_id: "user-1",
      guard_name: "Ramesh",
      started_at: new Date(START).toISOString(),
      ended_at: null,
    },
    gates: [{ id: "gate-1", name: "Main Gate", is_active: true }],
    flats: [
      gateFlat({ id: "flat-1", label: "B-203", resident_names: ["Asha"], can_ask_in_app: true }),
      gateFlat({ id: "flat-2", label: "A-101", resident_names: ["Ravi"], can_ask_in_app: false }),
    ],
    ...patch,
  };
}

/** A visit as the server sends it. */
export function visitOut(
  patch: Partial<VisitOut> = {},
  flat: Partial<VisitOut["flats"][number]> = {},
): VisitOut {
  return {
    id: "v1",
    kind: "guest",
    status: "waiting",
    visitor_name: "Amit",
    vehicle_number: null,
    company: null,
    party_size: 1,
    photo: null,
    gate_name: "Main Gate",
    arrived_at: new Date(START).toISOString(),
    asked_at: new Date(START).toISOString(),
    expires_at: new Date(START + 300_000).toISOString(),
    entered_at: null,
    left_at: null,
    call_from: new Date(START + 60_000).toISOString(),
    flats: [
      {
        flat_id: "flat-1",
        label: "B-203",
        decision: "pending",
        decided_via: null,
        decided_by: null,
        decided_by_user_id: null,
        decided_at: null,
        resident_check: null,
        ...flat,
      },
    ],
    ...patch,
  };
}
