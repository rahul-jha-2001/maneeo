import { colors, radius } from "@shared/theme";
import { createContext, useContext } from "react";

export { radius };

const lightColors = {
  bg: colors.canvas,
  card: colors.surface,
  raised: colors.raised,
  line: colors.line,
  text: colors.ink,
  muted: colors.muted,
  accent: colors.green,
  onAccent: colors.surface,
  soft: colors.sage,
  onSoft: colors.greenDeep,
  warn: colors.warningSoft,
  onWarn: colors.warning,
  danger: colors.error,
  onDanger: colors.surface,
  dangerSoft: colors.errorSoft,
  onDangerSoft: colors.error,
};

export type Palette = Record<keyof typeof lightColors, string>;
export const light: Palette = lightColors;

/** The gate at night: no bright surfaces. */
export const dark: Palette = {
  bg: "#10130F",
  card: "#1B201A",
  raised: "#262C25",
  line: "#3A4238",
  text: colors.canvas,
  muted: "#B4BCB0",
  accent: colors.turmeric,
  onAccent: colors.ink,
  soft: colors.greenNight,
  onSoft: colors.sage,
  warn: "#4A3410",
  onWarn: colors.turmericSoft,
  danger: "#8C1D18",
  onDanger: colors.errorSoft,
  dangerSoft: "#4A1512",
  onDangerSoft: colors.errorSoft,
};

export const type = {
  heading: "Baloo2_700Bold",
  body: "Mukta_400Regular",
  bold: "Mukta_700Bold",
} as const;

/** The guard presses in a hurry, often in gloves or rain: the gate keeps its extra large buttons. */
export const RoomyContext = createContext(false);
export const ThemeContext = createContext<Palette>(light);
export const usePalette = () => useContext(ThemeContext);
