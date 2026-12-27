import type { GateData, GateEventIn, NewVisit, ShiftIn, SyncOut, VisitOut } from "../api/types";
import type { Db, Tx } from "./db";
import { applyEvent, fromServer, type LocalVisit } from "./visitState";

export type Shift = {
  id: string;
  roleId: string;
  guardName: string;
  startedAt: string;
  pinVerified: boolean;
};

export type ShiftEndItem = { id: string; ended_at: string };

export type QueueItem = { pos: number; id: string } & (
  | { type: "event"; payload: GateEventIn }
  | { type: "shift_start"; payload: ShiftIn }
  | { type: "shift_end"; payload: ShiftEndItem }
);

export type Rejected = { pos: number; type: string; code: string; label: string; at: string };

/** An event without the fields the outbox fills in itself. */
export type EventDraft = {
  visit_id: string;
  kind: GateEventIn["kind"];
  flat_id?: string;
  decided_via?: "phone_call";
  visit?: NewVisit;
};

export type Snapshot = {
  data: GateData | null;
  shift: Shift | null;
  visits: LocalVisit[];
  unsent: number;
  rejected: Rejected[];
};

type Row = { pos: number; type: QueueItem["type"]; id: string; payload: string };

const parse = (row: Row): QueueItem =>
  ({ pos: row.pos, type: row.type, id: row.id, payload: JSON.parse(row.payload) }) as QueueItem;

async function getMeta<T>(tx: Tx, key: string): Promise<T | null> {
  const row = await tx.first<{ value: string }>("SELECT value FROM meta WHERE key = ?", key);
  return row ? (JSON.parse(row.value) as T) : null;
}

async function setMeta(tx: Tx, key: string, value: unknown): Promise<void> {
  if (value === null) await tx.run("DELETE FROM meta WHERE key = ?", key);
  else
    await tx.run(
      "INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
      key,
      JSON.stringify(value),
    );
}

/** Data saved by an older app has no daily help relations until the next download. */
async function getData(tx: Tx): Promise<GateData | null> {
  const data = await getMeta<GateData>(tx, "data");
  return data && { ...data, daily_help: data.daily_help.map((h) => ({ ...h, relations: h.relations ?? [] })) };
}

async function queued(tx: Tx): Promise<QueueItem[]> {
  return (await tx.all<Row>("SELECT * FROM outbox ORDER BY pos")).map(parse);
}

async function getVisit(tx: Tx, id: string): Promise<LocalVisit | null> {
  const row = await tx.first<{ data: string }>("SELECT data FROM visits WHERE id = ?", id);
  return row ? (JSON.parse(row.data) as LocalVisit) : null;
}

async function putVisit(tx: Tx, visit: LocalVisit): Promise<void> {
  await tx.run(
    "INSERT INTO visits (id, data) VALUES (?, ?) ON CONFLICT (id) DO UPDATE SET data = excluded.data",
    visit.id,
    JSON.stringify(visit),
  );
}

function withPassUses(data: GateData, passIds: (string | null | undefined)[]): GateData {
  return {
    ...data,
    passes: data.passes.map((pass) => ({
      ...pass,
      entries_left: Math.max(0, pass.entries_left - passIds.filter((id) => id === pass.id).length),
    })),
  };
}

function describe(item: QueueItem, visit: LocalVisit | null): string {
  if (item.type !== "event") return "";
  const flats = visit?.flats.map((f) => f.label).join(", ") ?? "";
  const who = visit?.visitorName ?? item.payload.visit?.visitor_name ?? "";
  return [item.payload.kind, flats, who].filter(Boolean).join(" · ");
}

async function moveToRejected(tx: Tx, item: QueueItem, code: string): Promise<void> {
  const event = item.type === "event" ? item.payload : null;
  const visit = event ? await getVisit(tx, event.visit_id) : null;
  const at =
    item.type === "event"
      ? item.payload.occurred_at
      : item.type === "shift_start"
        ? item.payload.started_at
        : item.payload.ended_at;
  await tx.run(
    "INSERT INTO rejected (type, id, payload, code, label, at) VALUES (?, ?, ?, ?, ?, ?)",
    item.type,
    item.id,
    JSON.stringify(item.payload),
    code,
    describe(item, visit),
    at,
  );
  await tx.run("DELETE FROM outbox WHERE pos = ?", item.pos);
}

export function createGateStore(db: Db, newId: () => string) {
  const enqueue = (tx: Tx, type: QueueItem["type"], id: string, visitId: string | null, payload: unknown) =>
    tx.run(
      "INSERT INTO outbox (type, id, visit_id, payload) VALUES (?, ?, ?, ?)",
      type,
      id,
      visitId,
      JSON.stringify(payload),
    );

  return {
    snapshot: () =>
      db.transaction(async (tx): Promise<Snapshot> => {
        const visits = await tx.all<{ data: string }>("SELECT data FROM visits");
        const count = await tx.first<{ n: number }>("SELECT COUNT(*) AS n FROM outbox");
        return {
          data: await getData(tx),
          shift: await getMeta<Shift>(tx, "shift"),
          visits: visits.map((v) => JSON.parse(v.data) as LocalVisit),
          unsent: count?.n ?? 0,
          rejected: await tx.all<Rejected>(
            "SELECT pos, type, code, label, at FROM rejected ORDER BY pos DESC",
          ),
        };
      }),

    /** Call after enrolment. A different gate phone record has its own numbering. */
    setDevice: (deviceId: string) =>
      db.transaction(async (tx) => {
        const current = await getMeta<string>(tx, "device_id");
        if (current && current !== deviceId) {
          // The old numbers and shifts mean nothing to the new record; keep the entries visible.
          for (const item of await queued(tx)) await moveToRejected(tx, item, "phone_replaced");
          await tx.run("DELETE FROM visits");
          await tx.run("DELETE FROM photos");
          for (const key of ["data", "shift", "last_seq"]) await setMeta(tx, key, null);
        }
        await setMeta(tx, "device_id", deviceId);
      }),

    saveData: (data: GateData) =>
      db.transaction(async (tx) => {
        const local = (await getMeta<number>(tx, "last_seq")) ?? 0;
        await setMeta(tx, "last_seq", Math.max(local, data.last_device_seq));
        const pending = (await queued(tx)).flatMap((i) =>
          i.type === "event" && i.payload.visit ? [i.payload.visit.pass_id] : [],
        );
        await setMeta(tx, "data", withPassUses(data, pending));
      }),

    startShift: (shift: Shift, upload: ShiftIn | null) =>
      db.transaction(async (tx) => {
        const open = await getMeta<Shift>(tx, "shift");
        if (open && open.id !== shift.id) {
          const end: ShiftEndItem = { id: open.id, ended_at: shift.startedAt };
          // Online, the server has already ended it while starting this one.
          if (upload) await enqueue(tx, "shift_end", open.id, null, end);
        }
        await setMeta(tx, "shift", shift);
        if (upload) await enqueue(tx, "shift_start", shift.id, null, upload);
      }),

    endShift: (endedAt: string) =>
      db.transaction(async (tx) => {
        const shift = await getMeta<Shift>(tx, "shift");
        if (!shift) return;
        const end: ShiftEndItem = { id: shift.id, ended_at: endedAt };
        await enqueue(tx, "shift_end", shift.id, null, end);
        await setMeta(tx, "shift", null);
      }),

    /**
     * Saves the events, their numbers and the new state of the visits in one transaction.
     * The screen may only change after this resolves.
     */
    record: (drafts: EventDraft[], occurredAt: string, photoUri?: string) =>
      db.transaction(async (tx) => {
        const shift = await getMeta<Shift>(tx, "shift");
        let data = await getData(tx);
        if (!shift || !data) throw new Error("no_shift");
        let seq = (await getMeta<number>(tx, "last_seq")) ?? 0;
        const labels = Object.fromEntries(data.flats.map((f) => [f.id, f.label]));
        for (const draft of drafts) {
          seq += 1;
          const event: GateEventIn = {
            ...draft,
            id: newId(),
            device_seq: seq,
            shift_id: shift.id,
            occurred_at: occurredAt,
          };
          const visit = applyEvent(await getVisit(tx, event.visit_id), event, labels);
          await putVisit(tx, visit);
          await enqueue(tx, "event", event.id, event.visit_id, event);
          if (event.visit?.pass_id) data = withPassUses(data, [event.visit.pass_id]);
          if (event.kind === "arrived" && photoUri)
            await tx.run(
              "INSERT OR REPLACE INTO photos (visit_id, uri) VALUES (?, ?)",
              event.visit_id,
              photoUri,
            );
        }
        await setMeta(tx, "last_seq", seq);
        await setMeta(tx, "data", data);
      }),

    /** The front of the queue: one shift step, or the events up to the next shift step. */
    nextBatch: (limit = 100) =>
      db.transaction(async (tx): Promise<QueueItem[]> => {
        const rows = (
          await tx.all<Row>("SELECT * FROM outbox ORDER BY pos LIMIT ?", limit)
        ).map(parse);
        if (rows[0] && rows[0].type !== "event") return [rows[0]];
        const end = rows.findIndex((r) => r.type !== "event");
        return end === -1 ? rows : rows.slice(0, end);
      }),

    /** An entry uploaded after the app stopped waiting for an answer was recorded offline. */
    markStaleOffline: (now: number) =>
      db.transaction(async (tx) => {
        const data = await getMeta<GateData>(tx, "data");
        const limit = (data?.visitor_response_seconds ?? 60) * 1000;
        for (const item of await queued(tx)) {
          if (item.type !== "event" || !item.payload.visit || item.payload.visit.offline) continue;
          if (now - Date.parse(item.payload.occurred_at) <= limit) continue;
          item.payload.visit.offline = true;
          await tx.run(
            "UPDATE outbox SET payload = ? WHERE pos = ?",
            JSON.stringify(item.payload),
            item.pos,
          );
        }
      }),

    done: (item: QueueItem) =>
      db.transaction((tx) => tx.run("DELETE FROM outbox WHERE pos = ?", item.pos)),

    reject: (item: QueueItem, code: string) =>
      db.transaction((tx) => moveToRejected(tx, item, code)),

    /** Applies the server's answer for each event. Returns how many left the queue. */
    settle: (batch: QueueItem[], results: SyncOut["results"]) =>
      db.transaction(async (tx) => {
        let settled = 0;
        for (const item of batch) {
          const result = results.find((r) => r.id === item.id);
          if (!result) continue;
          if (result.status === "rejected")
            await moveToRejected(tx, item, result.code ?? "unknown");
          else await tx.run("DELETE FROM outbox WHERE pos = ?", item.pos);
          settled += 1;
        }
        return settled;
      }),

    /** Takes the server's view and puts the not-yet-sent events back on top of it. */
    mergeVisits: (server: VisitOut[]) =>
      db.transaction(async (tx) => {
        const pending = (await queued(tx)).flatMap((i) => (i.type === "event" ? [i.payload] : []));
        const merged = new Map(server.map((v) => [v.id, fromServer(v)]));
        // A visit the server does not know yet keeps its local state, which has every step.
        const unknown = new Set<string>();
        for (const event of pending) {
          if (unknown.has(event.visit_id)) continue;
          const base = merged.get(event.visit_id);
          if (!base) {
            const local = await getVisit(tx, event.visit_id);
            if (!local) continue;
            unknown.add(event.visit_id);
            merged.set(event.visit_id, local);
            continue;
          }
          try {
            merged.set(event.visit_id, applyEvent(base, event));
          } catch {
            // The server is already past this step; its answer to the event will say so.
          }
        }
        await tx.run("DELETE FROM visits");
        for (const visit of merged.values()) await putVisit(tx, visit);
      }),

    /** Photos whose entry has reached the server. */
    photosToSend: () =>
      db.transaction((tx) =>
        tx.all<{ visit_id: string; uri: string }>(
          `SELECT visit_id, uri FROM photos p
           WHERE NOT EXISTS (SELECT 1 FROM outbox o WHERE o.visit_id = p.visit_id)
             AND NOT EXISTS (SELECT 1 FROM rejected r WHERE r.type = 'event'
                             AND r.payload LIKE '%"visit_id":"' || p.visit_id || '"%'
                             AND r.payload LIKE '%"kind":"arrived"%')`,
        ),
      ),

    photoSent: (visitId: string) =>
      db.transaction((tx) => tx.run("DELETE FROM photos WHERE visit_id = ?", visitId)),

    photoRejected: (photo: { visit_id: string; uri: string }, code: string, at: string) =>
      db.transaction(async (tx) => {
        await tx.run(
          "INSERT INTO rejected (type, id, payload, code, label, at) VALUES ('photo', ?, ?, ?, '', ?)",
          photo.visit_id,
          JSON.stringify(photo),
          code,
          at,
        );
        await tx.run("DELETE FROM photos WHERE visit_id = ?", photo.visit_id);
      }),
  };
}

export type GateStore = ReturnType<typeof createGateStore>;
