import { NetworkError } from "../src/api/client";
import { createGateEngine, type Saved } from "../src/gate/engine";
import { arrival, fakeServer, newId, START } from "./support/gate";

function setUp(first: Saved | null = null) {
  const { server, api } = fakeServer();
  const disk = { value: first };
  const deleted: string[] = [];
  const open = () =>
    createGateEngine({
      saved: {
        load: async () => disk.value,
        save: async (value) => {
          disk.value = JSON.parse(JSON.stringify(value)) as Saved;
        },
      },
      api,
      newId,
      now: () => START,
      photoForm: () => new FormData(),
      deletePhoto: (uri) => deleted.push(uri),
    });
  return { server, disk, deleted, open };
}

async function onShift() {
  const all = setUp();
  const engine = all.open();
  await engine.sync();
  await engine.startShift("guard-1", "Ramesh", "482915");
  return { ...all, engine };
}

describe("the gate works only with internet", () => {
  it("saves nothing without internet and says so", async () => {
    const { engine, server, disk } = await onShift();
    server.offline = true;
    await expect(engine.record([arrival("v1")], "file://a.jpg")).rejects.toThrow(NetworkError);
    expect(engine.getState()).toMatchObject({ online: false, visits: [] });
    expect(disk.value?.photos).toEqual([]);

    server.offline = false;
    await engine.sync();
    expect(engine.getState().online).toBe(true);
    expect(server.saved.size).toBe(0);
  });

  it("does not save an entry twice when the answer was lost and the guard tries again", async () => {
    const { engine, server } = await onShift();
    server.loseNextAnswer = true;
    await expect(engine.record([arrival("v1")])).rejects.toThrow(NetworkError);
    await engine.record([arrival("v1")]);
    expect(server.saved.size).toBe(1);
    expect(engine.getState().visits.map((v) => v.id)).toEqual(["v1"]);
  });

  it("gives the server's reason when it refuses a step", async () => {
    const { engine, server } = await onShift();
    server.reject = "ask_app_first";
    const yes = { visit_id: "v1", kind: "approved" as const, flat_id: "flat-1", decided_via: "phone_call" as const };
    await expect(engine.record([yes])).rejects.toMatchObject({ code: "ask_app_first" });
    server.reject = null;
    await engine.record([yes]);
    expect(server.saved.size).toBe(1);
  });

  it("records nothing without a shift", async () => {
    const { open, server } = setUp();
    await expect(open().record([arrival("v1")])).rejects.toMatchObject({ code: "no_open_shift" });
    expect(server.calls).toEqual([]);
  });

  it("starts and ends a shift only with the server, and never keeps the PIN", async () => {
    const { open, server, disk } = setUp();
    const engine = open();
    await expect(engine.startShift("guard-1", "Ramesh", "000000")).rejects.toMatchObject({ code: "wrong_pin" });
    server.offline = true;
    await expect(engine.startShift("guard-1", "Ramesh", "482915")).rejects.toThrow(NetworkError);
    expect(engine.getState().shift).toBeNull();

    server.offline = false;
    await engine.startShift("guard-1", "Ramesh", "482915");
    expect(JSON.stringify(disk.value)).not.toContain("482915");
    server.offline = true;
    await expect(engine.endShift()).rejects.toThrow(NetworkError);
    expect(engine.getState().shift?.guardName).toBe("Ramesh");
    server.offline = false;
    await engine.endShift();
    expect(disk.value?.shift).toBeNull();
  });

  it("keeps the shift when the app is closed, and drops it when the phone is set up again", async () => {
    const { open } = await onShift();
    const again = open();
    await again.load();
    expect(again.getState().shift?.guardName).toBe("Ramesh");
    await again.reset();
    const third = open();
    await third.load();
    expect(third.getState().shift).toBeNull();
  });

  it("sends the photo of a saved entry again if the internet stopped in between", async () => {
    const { engine, open, server, disk, deleted } = await onShift();
    await engine.record([arrival("v1")]);
    disk.value = { ...disk.value!, photos: [{ visitId: "v1", uri: "file://a.jpg" }] };
    const again = open();
    await again.load();
    server.offline = true;
    await again.sync();
    expect(deleted).toEqual([]);
    server.offline = false;
    await again.sync();
    expect(server.photos).toEqual(["/api/gate/visits/v1/photo"]);
    expect([deleted, disk.value.photos]).toEqual([["file://a.jpg"], []]);
  });

  it("finds a code made after the last download, and says when it cannot ask", async () => {
    const { engine, server } = await onShift();
    const pass = { ...server.data.passes[0]!, id: "pass-2", code: "654321" };
    server.data = { ...server.data, passes: [...server.data.passes, pass] };
    expect(await engine.findCode("654321")).toMatchObject({ type: "pass", pass: { id: "pass-2" } });
    expect(await engine.findCode("999999")).toBeNull();
    server.offline = true;
    await expect(engine.findCode("999999")).rejects.toThrow(NetworkError);
  });
});
