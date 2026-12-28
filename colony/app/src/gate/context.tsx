import { createContext, useContext, useEffect, useRef, useState, useSyncExternalStore, type ReactNode } from "react";
import { ActivityIndicator, AppState, Vibration } from "react-native";

import type { GateEngine, GateState } from "./engine";
import { openGate } from "./runtime";
import { answered, pollDelay, type VisitStatus } from "./visitState";

type Gate = { engine: GateEngine; state: GateState };

const GateContext = createContext<Gate | null>(null);

export function useGate(): Gate {
  const gate = useContext(GateContext);
  if (!gate) throw new Error("no gate");
  return gate;
}

function Running({ engine, children }: { engine: GateEngine; children: ReactNode }) {
  const state = useSyncExternalStore(engine.subscribe, engine.getState);

  // Felt in the pocket, so the guard need not keep looking for the answer.
  const statuses = useRef(new Map<string, VisitStatus>());
  useEffect(() => {
    if (answered(statuses.current, state.visits)) Vibration.vibrate(400);
    statuses.current = new Map(state.visits.map((v) => [v.id, v.status]));
  }, [state.visits]);

  // Ask the server for as long as the app is open: often while someone waits.
  useEffect(() => {
    let last = 0;
    const round = () => {
      last = Date.now();
      void engine.sync();
    };
    round();
    const timer = setInterval(() => {
      const { visits, online } = engine.getState();
      if (Date.now() - last >= pollDelay(visits, online, Date.now())) round();
    }, 1000);
    const sub = AppState.addEventListener("change", (s) => {
      if (s === "active") round();
    });
    return () => {
      clearInterval(timer);
      sub.remove();
    };
  }, [engine]);

  return <GateContext.Provider value={{ engine, state }}>{children}</GateContext.Provider>;
}

export function GateProvider({ children }: { children: ReactNode }) {
  const [engine, setEngine] = useState<GateEngine | null>(null);
  const [attempt, setAttempt] = useState(0);
  useEffect(() => {
    openGate().then(
      (gate) => setEngine(gate),
      () => setTimeout(() => setAttempt((n) => n + 1), 2000),
    );
  }, [attempt]);
  if (!engine) return <ActivityIndicator size="large" style={{ flex: 1 }} />;
  return <Running engine={engine}>{children}</Running>;
}
