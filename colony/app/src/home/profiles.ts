import type { Me, MeFlat } from "../api/types";

/** One "hat" a person can wear. The home screen shows one at a time. */
export type Profile = { key: string; societyId: string; societyName: string } & (
  | { kind: "resident"; flat: MeFlat }
  | { kind: "office" }
  | { kind: "worker" }
  | { kind: "secretary" }
  | { kind: "treasurer" }
  | { kind: "guard" }
);

export function buildProfiles(me: Me): Profile[] {
  const ownsBuilder = me.organizations.some((o) => o.role === "owner");
  const profiles: Profile[] = [];
  for (const society of me.societies) {
    const base = { societyId: society.id, societyName: society.name };
    const roles = new Set(society.roles.map((r) => r.role));
    const add = (kind: "office" | "worker" | "secretary" | "treasurer" | "guard") =>
      profiles.push({ ...base, kind, key: `${society.id}:${kind}` });
    for (const flat of society.flats)
      profiles.push({ ...base, kind: "resident", flat, key: `${society.id}:${flat.id}` });
    const builderOwner = ownsBuilder && !society.roles.length && !society.flats.length;
    if (roles.has("admin") || roles.has("manager") || builderOwner) add("office");
    if (roles.has("worker")) add("worker");
    if (roles.has("secretary")) add("secretary");
    if (roles.has("treasurer")) add("treasurer");
    // Guards work on the gate phone; this only explains that to them.
    if (roles.has("guard") && roles.size === 1 && !society.flats.length) add("guard");
  }
  return profiles;
}

export function pickProfile(profiles: Profile[], saved: string | null): Profile | null {
  return profiles.find((p) => p.key === saved) ?? profiles[0] ?? null;
}
