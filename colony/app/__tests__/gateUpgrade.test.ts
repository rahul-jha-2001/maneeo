import type { GateData } from "../src/api/types";
import { openDb } from "../src/gate/db";
import { createGateStore } from "../src/gate/store";
import { gateData, newId } from "./support/gate";
import { sqliteDriver } from "./support/sqlite";

it("reads daily help saved by an older app, which had no relations", async () => {
  const { driver } = sqliteDriver();
  const db = await openDb(driver);
  const help = { id: "help-1", code: "4321", name: "Sunita", work_type: "Cook", flat_ids: ["flat-1"], photo: null };
  const old = { ...gateData(), daily_help: [help] };
  await db.transaction((tx) => tx.run("INSERT INTO meta (key, value) VALUES ('data', ?)", JSON.stringify(old)));

  const { data } = await createGateStore(db, newId).snapshot();
  expect(data?.daily_help[0]).toMatchObject({ name: "Sunita", relations: [] as GateData["daily_help"][0]["relations"] });
});
