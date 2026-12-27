import { createContext, useContext, useEffect, useState, useSyncExternalStore, type ReactNode } from "react";
import { ActivityIndicator, AppState } from "react-native";

import type { GateEngine, GateState } from "./engine";
import { openGate } from "./runtime";
import { pollDelay } from "./visitState";

type Gate = { engine: GateEngine; state: GateState };

const GateContext = createContext<Gate | null>(null);

export function useGate(): Gate {
  const gate = useContext(GateContext);
  if (!gate) throw new Error("no gate");
  return gate;
}

function Running({ engine, children }: { engine: GateEngine; children: ReactNode }) {
  const state = useSyncExternalStore(engine.subscribe, engine.getState);

  // Upload and poll for as long as the app is open: often while someone waits.
  useEffect(() => {
    let last = 0;
    const round = () => {
      last = Date.now();
      void engine.sync();
    };
    round();
    const timer = setInterval(() => {
      if (Date.now() - last >= pollDelay(engine.getState().visits, Date.now())) round();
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
      (gate) => setEngine(gate.engine),
      () => setTimeout(() => setAttempt((n) => n + 1), 2000),
    );
  }, [attempt]);
  if (!engine) return <ActivityIndicator size="large" style={{ flex: 1 }} />;
  return <Running engine={engine}>{children}</Running>;
}
