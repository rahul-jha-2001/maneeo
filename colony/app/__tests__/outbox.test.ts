import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

import { ApiError } from "../src/api/client";
import type { GateEventIn } from "../src/api/types";
import { openDb, type Db } from "../src/gate/db";
import { createGateEngine } from "../src/gate/engine";
import { createGateStore } from "../src/gate/store";
import { arrival, fakeServer, gateData, newId, START } from "./support/gate";
import { Crash, memoryDb, sqliteDriver } from "./support/sqlite";

function phone(db: Db, fake = fakeServer(), clock = { now: START }) {
  const store = createGateStore(db, newId);
  const engine = createGateEngine({
    store,
    api: fake.api,
    newId,
    now: () => clock.now,
    photoForm: () => new FormData(),
  });
  return { store, engine, clock, ...fake };
}

async function onShift(fake = fakeServer()) {
  const device = phone(await memoryDb(), fake);
  await device.engine.sync();
  await device.engine.startShift("guard-1", "Ramesh", "123456");
  await device.engine.sync();
  return device;
}

/** Records and waits for the upload it kicked off. */
async function record(d: Awaited<ReturnType<typeof onShift>>, ...args: Parameters<typeof d.engine.record>) {
  await d.engine.record(...args);
  await d.engine.sync();
}

const seqs = (events: Iterable<GateEventIn>) => [...events].map((e) => e.device_seq);

describe("gate outbox", () => {
  it("saves offline entries and uploads them in order when the internet returns", async () => {
    const d = await onShift();
    d.server.offline = true;
    for (let i = 1; i <= 3; i++) await record(d, [arrival(`v${i}`)]);
    expect(d.engine.getState()).toMatchObject({ unsent: 3, online: false });
    expect(d.engine.getState().visits).toHaveLength(3);

    d.server.offline = false;
    await d.engine.sync();
    expect(seqs(d.server.saved.values())).toEqual([1, 2, 3]);
    expect(d.engine.getState()).toMatchObject({ unsent: 0, online: true });
  });

  it("uploads a night of entries in batches of 100", async () => {
    const d = await onShift();
    d.server.offline = true;
    await d.store.record(
      Array.from({ length: 230 }, (_, i) => arrival(`v${i}`)),
      new Date(START).toISOString(),
    );
    d.server.offline = false;
    await d.engine.sync();
    expect(d.server.batches).toEqual([100, 100, 30]);
    expect(d.server.saved.size).toBe(230);
  });

  it("sends again after a lost answer, without duplicates or loss", async () => {
    const d = await onShift();
    d.server.loseNextAnswer = true;
    await record(d, [arrival("v1")]);
    expect(d.engine.getState().unsent).toBe(1);
    await d.engine.sync();
    await d.engine.sync();
    expect(d.server.saved.size).toBe(1);
    expect(d.server.batches).toEqual([1, 1]);
    expect(d.engine.getState()).toMatchObject({ unsent: 0, rejected: [] });
  });

  it("keeps a rejected entry on a visible list and carries on with the rest", async () => {
    const d = await onShift();
    d.server.offline = true;
    await record(d, [arrival("v1")]);
    await record(d, [arrival("v2")]);
    d.server.offline = false;
    d.server.reject.set(1, "unknown_flat");
    await d.engine.sync();
    expect(d.engine.getState().unsent).toBe(0);
    expect(d.engine.getState().rejected).toMatchObject([{ code: "unknown_flat" }]);
    expect(d.engine.getState().rejected[0]!.label).toContain("B-203");
    expect(seqs(d.server.saved.values())).toEqual([2]);
  });

  it("finds the one entry the server cannot read and sends the others", async () => {
    const d = await onShift();
    const api = d.api;
    const engine = createGateEngine({
      store: d.store,
      newId,
      now: () => START,
      photoForm: () => new FormData(),
      api: async (path, request) => {
        const events = (request?.body as { events?: GateEventIn[] } | undefined)?.events;
        if (events?.some((e) => e.visit_id === "bad"))
          throw new ApiError(422, "unprocessable_entity", "");
        return api(path, request);
      },
    });
    await engine.load();
    for (const id of ["v1", "bad", "v3"])
      await d.store.record([arrival(id)], new Date(START).toISOString());
    await engine.sync();
    expect([...d.server.saved.values()].map((e) => e.visit_id)).toEqual(["v1", "v3"]);
    expect(engine.getState().rejected).toMatchObject([{ code: "unprocessable_entity" }]);
    expect(engine.getState().unsent).toBe(0);
  });

  it.each([500, 429, 403])("keeps everything when the server answers %i", async (status) => {
    const d = await onShift();
    d.server.fail = new ApiError(status, "x", "");
    await record(d, [arrival("v1")]);
    expect(d.engine.getState()).toMatchObject({ unsent: 1, rejected: [] });
    d.server.fail = null;
    await d.engine.sync();
    expect(d.server.saved.size).toBe(1);
  });

  it("keeps everything when the office switched the phone off", async () => {
    const d = await onShift();
    d.server.fail = new ApiError(401, "gate_phone_not_registered", "");
    await record(d, [arrival("v1")]);
    expect(d.engine.getState()).toMatchObject({ unsent: 1, revoked: true, rejected: [] });
  });

  it("sends an offline shift before its entries, with no PIN, and its end after them", async () => {
    const d = phone(await memoryDb());
    await d.engine.sync();
    d.server.offline = true;
    const shift = await d.engine.startShift("guard-1", "Ramesh", "123456");
    expect(shift.pinVerified).toBe(false);
    await record(d, [arrival("v1")]);
    await d.engine.endShift();
    await d.engine.sync();

    d.server.offline = false;
    d.server.calls.length = 0;
    await d.engine.sync();
    expect(d.server.calls.slice(0, 3)).toEqual([
      "/api/gate/shifts",
      "/api/gate/sync",
      `/api/gate/shifts/${shift.id}/end`,
    ]);
    expect(d.server.shifts.get(shift.id)?.pin).toBeNull();
    expect(d.server.saved.size).toBe(1);
  });

  it("never writes the PIN to the phone", async () => {
    const written: string[] = [];
    const real = sqliteDriver().driver;
    const db = await openDb({
      ...real,
      run: (sql, params) => {
        written.push(JSON.stringify(params));
        return real.run(sql, params);
      },
    });
    const d = phone(db);
    await d.engine.sync();
    d.server.offline = true;
    await d.engine.startShift("guard-1", "Ramesh", "987654");
    expect(written.join()).not.toContain("987654");
  });

  it("does not start a shift on a wrong PIN", async () => {
    const d = phone(await memoryDb());
    await d.engine.sync();
    await expect(d.engine.startShift("guard-1", "Ramesh", "000000")).rejects.toMatchObject({
      code: "wrong_pin",
    });
    expect(d.engine.getState().shift).toBeNull();
  });

  it("marks an entry offline once it is too late to ask the resident", async () => {
    const d = await onShift();
    d.server.offline = true;
    await record(d, [arrival("v1")]);
    d.server.offline = false;
    d.clock.now += 61_000;
    await d.engine.sync();
    expect([...d.server.saved.values()][0]!.visit!.offline).toBe(true);
  });
});

describe("sequence numbers", () => {
  it("continues from the server's number after a reinstall", async () => {
    const fake = fakeServer();
    fake.server.data = gateData({ last_device_seq: 41 });
    const d = await onShift(fake);
    await record(d, [arrival("v1")]);
    expect(seqs(d.server.saved.values())).toEqual([42]);
  });

  it("keeps the local number when the server is behind", async () => {
    const d = await onShift();
    d.server.offline = true;
    await record(d, [arrival("v1")]);
    await record(d, [arrival("v2")]);
    await d.store.saveData(gateData({ last_device_seq: 0 }));
    await record(d, [arrival("v3")]);
    d.server.offline = false;
    await d.engine.sync();
    expect(seqs(d.server.saved.values())).toEqual([1, 2, 3]);
  });

  it("keeps unsent entries visible when the phone is enrolled as a new gate phone", async () => {
    const d = await onShift();
    await d.store.setDevice("old");
    d.server.offline = true;
    await record(d, [arrival("v1")]);
    await d.store.setDevice("new");
    const snapshot = await d.store.snapshot();
    expect(snapshot).toMatchObject({ unsent: 0, shift: null });
    expect(snapshot.rejected).toMatchObject([{ code: "phone_replaced" }]);
  });
});

describe("local rules", () => {
  it("counts a pass entry at once and keeps counting it until it is uploaded", async () => {
    const d = await onShift();
    d.server.offline = true;
    const useIt = async (visit: string) => {
      const match = await d.engine.findCode("123456");
      expect(match?.type).toBe("pass");
      await record(d, [
        { ...arrival(visit), visit: { ...arrival(visit).visit, pass_id: "pass-1" } },
        { visit_id: visit, kind: "entered" },
      ]);
    };
    await useIt("v1");
    await d.store.saveData(gateData()); // server still says 2 left
    await useIt("v2");
    expect(await d.engine.findCode("123456")).toBeNull();
    expect(d.engine.getState().visits.map((v) => v.status)).toEqual(["inside", "inside"]);
  });

  it("refuses a second Left for the same visitor and saves no event", async () => {
    const d = await onShift();
    await record(d, [arrival("v1")]);
    await record(d, [
      { visit_id: "v1", kind: "approved", flat_id: "flat-1", decided_via: "phone_call" },
    ]);
    await record(d, [{ visit_id: "v1", kind: "entered" }]);
    d.server.offline = true;
    await record(d, [{ visit_id: "v1", kind: "left" }]);
    await expect(d.engine.record([{ visit_id: "v1", kind: "left" }])).rejects.toThrow();
    expect(d.engine.getState().unsent).toBe(1);
  });

  it("shows unsent steps on top of what the server says", async () => {
    const d = await onShift();
    d.server.offline = true;
    await record(d, [arrival("v1")]);
    await d.store.mergeVisits([]);
    expect((await d.store.snapshot()).visits).toHaveLength(1);
  });
});

describe("the app dying between any two steps", () => {
  const dir = mkdtempSync(join(tmpdir(), "colony-outbox-"));
  afterAll(() => rmSync(dir, { recursive: true, force: true }));

  const occurred = new Date(START).toISOString();

  async function prepare(path: string) {
    const connection = sqliteDriver(path);
    const store = createGateStore(await openDb(connection.driver), newId);
    await store.saveData(gateData());
    await store.startShift(
      { id: "s1", membershipId: "guard-1", guardName: "Ramesh", startedAt: occurred, pinVerified: true },
      null,
    );
    connection.close();
  }

  /** Records one entry, then sends and settles it; dies before statement ``failAt``. */
  async function night(path: string, failAt: number | undefined, sent: GateEventIn[]) {
    const connection = sqliteDriver(path, failAt);
    let returned = false;
    try {
      const store = createGateStore(await openDb(connection.driver), newId);
      await store.record([arrival("v1")], occurred);
      returned = true;
      const batch = await store.nextBatch();
      for (const item of batch) if (item.type === "event") sent.push(item.payload);
      await store.settle(
        batch,
        batch.map((b) => ({ id: b.id, status: "saved" as const, code: null })),
      );
    } catch (error) {
      if (!(error instanceof Crash)) throw error;
    }
    const statements = connection.statements();
    connection.close();
    return { returned, statements };
  }

  it("never leaves half an entry and never loses one the screen showed", async () => {
    const whole = join(dir, "whole.db");
    await prepare(whole);
    const { statements } = await night(whole, undefined, []);
    expect(statements).toBeGreaterThan(10);

    for (let failAt = 1; failAt <= statements; failAt++) {
      const path = join(dir, `${failAt}.db`);
      await prepare(path);
      const sent: GateEventIn[] = [];
      const { returned } = await night(path, failAt, sent);

      const connection = sqliteDriver(path);
      const store = createGateStore(await openDb(connection.driver), newId);
      const after = await store.snapshot();
      const saved = after.visits.length === 1;
      if (returned) expect(saved).toBe(true);
      // Visit, event and number are all there or all missing.
      if (!saved) expect({ unsent: after.unsent, sent }).toEqual({ unsent: 0, sent: [] });
      // Anything not confirmed as settled is still queued with the same id and number.
      if (after.unsent) {
        const [item] = await store.nextBatch();
        expect(item!.type === "event" && item!.payload.device_seq).toBe(1);
        if (sent[0]) expect(item!.id).toBe(sent[0].id);
      } else if (saved) expect(sent).toHaveLength(1);
      await store.record([arrival("v2")], occurred);
      const next = (await store.nextBatch()).at(-1)!;
      expect(next.type === "event" && next.payload.device_seq).toBe(saved ? 2 : 1);
      connection.close();
    }
  });
});

describe("visitor photos", () => {
  it("uploads the photo after its entry, then removes it from the phone", async () => {
    const d = await onShift();
    const removed: string[] = [];
    const engine = createGateEngine({
      store: d.store,
      api: d.api,
      newId,
      now: () => START,
      photoForm: () => new FormData(),
      deletePhoto: (uri) => removed.push(uri),
    });
    await engine.load();
    d.server.offline = true;
    await engine.record([arrival("v1")], "file://photo.jpg");
    await engine.sync();
    expect(removed).toEqual([]);

    d.server.offline = false;
    d.server.calls.length = 0;
    await engine.sync();
    const sync = d.server.calls.indexOf("/api/gate/sync");
    expect(d.server.calls.indexOf("/api/gate/visits/v1/photo")).toBeGreaterThan(sync);
    expect(removed).toEqual(["file://photo.jpg"]);
  });
});
