import { ApiError, NetworkError, type Api, type Request } from "../../src/api/client";
import type { GateData, GateEventIn, ShiftIn, VisitOut } from "../../src/api/types";
import { applyEvent, type LocalVisit } from "../../src/gate/visitState";

export const START = Date.parse("2026-12-27T17:00:00Z");

export function gateData(patch: Partial<GateData> = {}): GateData {
  return {
    server_time: new Date(START).toISOString(),
    visitor_response_seconds: 60,
    visitor_photo_required: false,
    last_device_seq: 0,
    guards: [{ membership_id: "guard-1", name: "Ramesh" }],
    flats: [
      { id: "flat-1", label: "B-203", resident_names: ["Asha"], can_ask_in_app: true },
      { id: "flat-2", label: "A-101", resident_names: ["Ravi"], can_ask_in_app: false },
    ],
    passes: [
      {
        id: "pass-1",
        code: "123456",
        flat_id: "flat-1",
        visitor_name: "Amit",
        valid_from: new Date(START - 3600_000).toISOString(),
        valid_until: new Date(START + 3600_000).toISOString(),
        entries_left: 2,
      },
    ],
    daily_help: [],
    ...patch,
  };
}

function visitsFrom(events: Iterable<GateEventIn>): VisitOut[] {
  const visits = new Map<string, LocalVisit>();
  for (const event of events)
    visits.set(event.visit_id, applyEvent(visits.get(event.visit_id) ?? null, event));
  return [...visits.values()].map((v) => ({
    id: v.id,
    kind: v.kind,
    status: v.status,
    visitor_name: v.visitorName,
    vehicle_number: v.vehicle,
    company: v.company,
    party_size: v.partySize,
    photo: null,
    gate_name: "Main Gate",
    arrived_at: v.arrivedAt,
    entered_at: v.enteredAt,
    left_at: v.leftAt,
    answer_by: null,
    flats: v.flats.map((f) => ({
      flat_id: f.flatId,
      label: f.label || "B-203",
      decision: f.decision,
      decided_via: null,
      decided_by: null,
      decided_at: null,
      resident_check: null,
    })),
  }));
}

/** Behaves like the server's gate routes as far as the outbox is concerned. */
export function fakeServer() {
  const server = {
    offline: false,
    /** The request arrives and is saved, but the answer never reaches the phone. */
    loseNextAnswer: false,
    data: gateData(),
    saved: new Map<string, GateEventIn>(),
    shifts: new Map<string, ShiftIn>(),
    calls: [] as string[],
    batches: [] as number[],
    reject: new Map<number, string>(),
    fail: null as ApiError | null,
  };
  const api: Api = async <T>(path: string, request: Request = {}): Promise<T> => {
    server.calls.push(path);
    if (server.offline) throw new NetworkError("network");
    if (server.fail) throw server.fail;
    let answer: unknown = {};
    if (path === "/api/gate/data") answer = server.data;
    else if (path === "/api/gate/visits") answer = visitsFrom(server.saved.values());
    else if (path === "/api/gate/shifts") {
      const body = request.body as ShiftIn;
      if (body.pin === "000000") throw new ApiError(401, "wrong_pin", "Wrong PIN");
      if (!server.shifts.has(body.id)) server.shifts.set(body.id, body);
      answer = { id: body.id, pin_verified: body.pin != null };
    } else if (path === "/api/gate/sync") {
      const { events } = request.body as { events: GateEventIn[] };
      server.batches.push(events.length);
      answer = {
        results: events.map((event) => {
          const code = !server.shifts.has(event.shift_id)
            ? "unknown_shift"
            : server.reject.get(event.device_seq);
          if (code) return { id: event.id, status: "rejected", code };
          if (server.saved.has(event.id)) return { id: event.id, status: "already_saved" };
          server.saved.set(event.id, event);
          return { id: event.id, status: "saved" };
        }),
      };
    }
    if (server.loseNextAnswer && request.method === "POST") {
      server.loseNextAnswer = false;
      throw new NetworkError("network");
    }
    return answer as T;
  };
  return { server, api };
}

export const arrival = (visitId: string, flatIds = ["flat-1"]) => ({
  visit_id: visitId,
  kind: "arrived" as const,
  visit: { kind: "delivery" as const, flat_ids: flatIds, party_size: 1, offline: false },
});

let ids = 0;
export const newId = () => `id-${(ids += 1)}`;
