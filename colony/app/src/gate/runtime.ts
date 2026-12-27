import { randomUUID } from "expo-crypto";

import { createApi } from "../api/client";
import type { EnrolOut } from "../api/types";
import { API_URL } from "../config";
import { storage } from "../storage";
import { createGateEngine, type GateEngine } from "./engine";
import { openGateDb } from "./expoSqlite";
import { deletePhoto, photoForm } from "./photos";
import { createGateStore, type GateStore } from "./store";

const KEY = "gate_phone";

export type GatePhone = EnrolOut;

let opened: Promise<{ engine: GateEngine; store: GateStore }> | null = null;

export async function loadGatePhone(): Promise<GatePhone | null> {
  const saved = await storage.get(KEY);
  return saved ? (JSON.parse(saved) as GatePhone) : null;
}

/** One database and one engine for the life of the app. */
export function openGate() {
  opened ??= (async () => {
    const store = createGateStore(await openGateDb(), randomUUID);
    // Also here, in case the app died right after enrolling.
    const enrolled = await loadGatePhone();
    if (enrolled) await store.setDevice(enrolled.device_id);
    const api = createApi({
      baseUrl: API_URL,
      // The guard should not wait long on a weak connection; unsent entries are retried.
      timeoutMs: 10000,
      headers: async (): Promise<Record<string, string>> => {
        const phone = await loadGatePhone();
        return phone ? { "X-Gate-Token": phone.token } : {};
      },
    });
    const engine = createGateEngine({ store, api, newId: randomUUID, photoForm, deletePhoto });
    await engine.load();
    return { engine, store };
  })();
  opened.catch(() => {
    opened = null;
  });
  return opened;
}

export async function enrol(code: string): Promise<GatePhone> {
  const api = createApi({ baseUrl: API_URL, headers: async () => ({}) });
  const phone = await api<GatePhone>("/api/gate/enrol", {
    method: "POST",
    body: { enrol_code: code.trim() },
  });
  // The code works only once, so keep the token before anything else.
  await storage.set(KEY, JSON.stringify(phone));
  const { store, engine } = await openGate();
  await store.setDevice(phone.device_id);
  await engine.load();
  return phone;
}
