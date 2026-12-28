import { createContext, useContext } from "react";

import { dark, light } from "../ui/theme";

export type GateTheme = "auto" | "day" | "night";

/** Auto is day from 6:00 to 18:00 by the phone's clock. */
export function gatePalette(choice: GateTheme, now: number) {
  const hour = new Date(now).getHours();
  return choice === "day" || (choice === "auto" && hour >= 6 && hour < 18) ? light : dark;
}

export const GateThemeContext = createContext<{ choice: GateTheme; choose: (next: GateTheme) => void }>({
  choice: "auto",
  choose: () => {},
});
export const useGateTheme = () => useContext(GateThemeContext);
