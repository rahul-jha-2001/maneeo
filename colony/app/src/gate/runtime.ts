import { randomUUID } from "expo-crypto";

import { createApi } from "../api/client";
import type { EnrolOut } from "../api/types";
import { API_URL } from "../config";
import { storage } from "../storage";
import { createGateEngine, type GateEngine, type Saved } from "./engine";
import { deletePhoto, photoForm } from "./photos";

const KEY = "gate_phone";
const SAVED = "gate_saved";

export type GatePhone = EnrolOut;

let opened: Promise<GateEngine> | null = null;

export async function loadGatePhone(): Promise<GatePhone | null> {
  const saved = await storage.get(KEY);
  return saved ? (JSON.parse(saved) as GatePhone) : null;
}

/** One engine for the life of the app. */
export function openGate() {
  opened ??= (async () => {
    const api = createApi({
      baseUrl: API_URL,
      // The guard should not wait long on a weak connection; they can press again.
      timeoutMs: 10000,
      headers: async (): Promise<Record<string, string>> => {
        const phone = await loadGatePhone();
        return phone ? { "X-Gate-Token": phone.token } : {};
      },
    });
    const saved = {
      load: async () => {
        const text = await storage.get(SAVED);
        return text ? (JSON.parse(text) as Saved) : null;
      },
      save: (value: Saved) => storage.set(SAVED, JSON.stringify(value)),
    };
    const engine = createGateEngine({ saved, api, newId: randomUUID, photoForm, deletePhoto });
    await engine.load();
    return engine;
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
  // Every code makes a new gate phone record, so a shift from before is over.
  await (await openGate()).reset();
  return phone;
}
