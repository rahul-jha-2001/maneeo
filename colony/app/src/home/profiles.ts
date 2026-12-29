import type { Me, MeFlat } from "../api/types";
import { can } from "./access";

/** One "hat" a person can wear. The home screen shows one at a time. */
export type Profile = { key: string; societyId: string; societyName: string } & (
  | { kind: "resident"; flat: MeFlat }
  | { kind: "office" }
  | { kind: "worker" }
  | { kind: "secretary" }
  | { kind: "accountant" }
  | { kind: "guard" }
);

export function buildProfiles(me: Me): Profile[] {
  const profiles: Profile[] = [];
  for (const society of me.societies) {
    const base = { societyId: society.id, societyName: society.name };
    const roles = new Set(society.roles.map((r) => r.role));
    const add = (kind: "office" | "worker" | "secretary" | "accountant" | "guard") =>
      profiles.push({ ...base, kind, key: `${society.id}:${kind}` });
    for (const flat of society.flats)
      profiles.push({ ...base, kind: "resident", flat, key: `${society.id}:${flat.id}` });
    const office = (["requests", "people", "gate"] as const).some((p) => can(me, society.id, p));
    if (office) add("office");
    if (roles.has("worker")) add("worker");
    if (society.roles.some((r) => r.block_id)) add("secretary");
    if (!office && can(me, society.id, "money")) add("accountant");
    // Admin and manager open gate entry from their office home; others with gate_entry get a Guard hat.
    if (!office && can(me, society.id, "gate_entry")) add("guard");
  }
  return profiles;
}

export function pickProfile(profiles: Profile[], saved: string | null): Profile | null {
  return profiles.find((p) => p.key === saved) ?? profiles[0] ?? null;
}
