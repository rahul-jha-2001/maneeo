import { useEffect, useSyncExternalStore } from "react";

import { storage } from "../storage";
import { dark, light } from "../ui/theme";

export type GateTheme = "auto" | "day" | "night";

/** Auto is day from 6:00 to 18:00 by the phone's clock. */
export function gatePalette(choice: GateTheme, now: number) {
  const hour = new Date(now).getHours();
  return choice === "day" || (choice === "auto" && hour >= 6 && hour < 18) ? light : dark;
}

let currentChoice: GateTheme = "auto";
let loaded = false;
const listeners = new Set<() => void>();

function setChoice(next: GateTheme) {
  currentChoice = next;
  listeners.forEach((fn) => fn());
}

export function useGateTheme(): { choice: GateTheme; choose: (next: GateTheme) => void } {
  const choice = useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => currentChoice,
  );

  useEffect(() => {
    if (loaded) return;
    loaded = true;
    storage.get("gate_theme").then(
      (saved) => {
        if (saved === "auto" || saved === "day" || saved === "night") setChoice(saved);
      },
      () => undefined,
    );
  }, []);

  return {
    choice,
    choose: (next: GateTheme) => {
      setChoice(next);
      void storage.set("gate_theme", next);
    },
  };
}
