import type { GateData, GateHelp, GatePass } from "../api/types";

export type CodeMatch = { type: "pass"; pass: GatePass } | { type: "help"; help: GateHelp };

/** Guest passes have 6 digits, daily help 4. ``serverNow`` is the phone clock plus its offset. */
export function findCode(data: GateData, code: string, serverNow: number): CodeMatch | null {
  if (code.length === 4) {
    const help = data.daily_help.find((h) => h.code === code);
    return help ? { type: "help", help } : null;
  }
  const pass = data.passes.find(
    (p) =>
      p.code === code &&
      p.entries_left > 0 &&
      Date.parse(p.valid_from) <= serverNow &&
      serverNow <= Date.parse(p.valid_until),
  );
  return pass ? { type: "pass", pass } : null;
}
