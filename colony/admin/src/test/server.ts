import { vi } from "vitest";

import type { Schemas } from "../api/types";

export interface Sent {
  method: string;
  path: string;
  search: URLSearchParams;
  body: unknown;
  auth: string | null;
}

type Reply = unknown | ((sent: Sent) => unknown);

export class Status {
  constructor(
    readonly status: number,
    readonly body: unknown,
  ) {}
}

export const apiError = (status: number, code: string, message = "") =>
  new Status(status, { error: { code, message, details: {} } });

/** Answers ``fetch`` from a table of "METHOD /path" and records what was sent. */
export function serve(routes: Record<string, Reply>) {
  const sent: Sent[] = [];
  vi.stubGlobal("fetch", async (request: Request) => {
    const url = new URL(request.url);
    const text = request.method === "GET" ? "" : await request.text();
    const entry: Sent = {
      method: request.method,
      path: url.pathname,
      search: url.searchParams,
      body: text.startsWith("{") ? JSON.parse(text) : text,
      auth: request.headers.get("Authorization"),
    };
    sent.push(entry);
    const key = `${entry.method} ${entry.path}`;
    if (!(key in routes)) return Response.json({ error: { code: "not_found" } }, { status: 404 });
    let reply = routes[key];
    if (typeof reply === "function") reply = reply(entry);
    if (reply instanceof Status) return Response.json(reply.body, { status: reply.status });
    return Response.json(reply);
  });
  return sent;
}

export const SOCIETY = "s1";
export const S = `/api/societies/${SOCIETY}`;

type Role = Schemas["MeRole"]["role"];

// As ROLE_PERMISSIONS in the backend's access.py.
const PERMISSIONS: Record<Role, string[]> = {
  admin: ["settings", "admins", "staff", "people", "see_people", "requests", "see_requests", "gate", "gate_entry", "notices", "money"],
  manager: ["staff", "people", "see_people", "requests", "see_requests", "gate", "gate_entry", "notices"],
  accountant: ["see_people", "money"],
  secretary: ["see_people", "see_requests", "notices"],
  worker: [],
  guard: ["gate_entry"],
};

/** A secretary's role belongs to a block, as the backend requires. */
export function me(roles: Role[]): Schemas["Me"] {
  return {
    user: { id: "u1", name: "Asha", phone: "+919999999999", language: "en" },
    societies: [
      {
        id: SOCIETY,
        name: "Green Park",
        roles: roles.map((role) => ({
          role_id: `m-${role}`,
          role,
          block_id: role === "secretary" ? "ba" : null,
          permissions: PERMISSIONS[role],
        })),
        flats: [],
      },
    ],
  };
}

export const society: Schemas["SocietyOut"] = {
  id: SOCIETY,
  name: "Green Park",
  address: null,
  city: null,
  state: null,
  pincode: null,
  visitor_response_seconds: 60,
  gate_retention_days: 90,
  request_auto_close_days: 3,
};

export function base(roles: Role[]) {
  return {
    "POST /api/auth/session": me(roles),
    "GET /api/me": me(roles),
    [`GET ${S}`]: society,
  };
}
