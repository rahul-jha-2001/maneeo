import { ApiError, NetworkError, type Api, type Request } from "../../src/api/client";
import type { GateData, GateEventIn, ShiftIn, VisitOut } from "../../src/api/types";

export const START = Date.parse("2026-12-27T17:00:00Z");

export function gateData(patch: Partial<GateData> = {}): GateData {
  return {
    server_time: new Date(START).toISOString(),
    visitor_response_seconds: 60,
    guards: [{ role_id: "guard-1", name: "Ramesh" }],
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

/** A visit as the server sends it. */
export function visitOut(patch: Partial<VisitOut> = {}, flat: Partial<VisitOut["flats"][number]> = {}): VisitOut {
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
    entered_at: null,
    left_at: null,
    answer_by: null,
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

/** Behaves like the server's gate routes as far as the engine is concerned. */
export function fakeServer() {
  const server = {
    offline: false,
    /** The request arrives and is saved, but the answer never reaches the phone. */
    loseNextAnswer: false,
    data: gateData(),
    saved: new Map<string, GateEventIn>(),
    shifts: new Map<string, ShiftIn>(),
    calls: [] as string[],
    photos: [] as string[],
    reject: null as string | null,
    fail: null as ApiError | null,
  };
  const api: Api = async <T>(path: string, request: Request = {}): Promise<T> => {
    server.calls.push(path);
    if (server.offline) throw new NetworkError("network");
    if (server.fail) throw server.fail;
    let answer: unknown = {};
    if (path === "/api/gate/data") answer = server.data;
    else if (path === "/api/gate/visits")
      answer = [...server.saved.values()].filter((e) => e.kind === "arrived").map((e) => visitOut({ id: e.visit_id }));
    else if (path === "/api/gate/shifts") {
      const body = request.body as ShiftIn;
      if (body.pin === "000000") throw new ApiError(401, "wrong_pin", "Wrong PIN");
      server.shifts.set(body.id, body);
      answer = { id: body.id, started_at: new Date(START).toISOString() };
    } else if (path.endsWith("/photo")) server.photos.push(path);
    else if (path === "/api/gate/sync") {
      const { events } = request.body as { events: GateEventIn[] };
      answer = {
        results: events.map(({ id, ...event }) => {
          if (server.reject) return { id, status: "rejected", code: server.reject };
          const status = server.saved.has(id) ? "already_saved" : "saved";
          server.saved.set(id, { id, ...event });
          return { id, status };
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
  visit: { kind: "delivery" as const, flat_ids: flatIds, party_size: 1 },
});

let ids = 0;
export const newId = () => `id-${(ids += 1)}`;
