import type { Me, MeSociety } from "../src/api/types";
import { toIndianPhone } from "../src/auth/AuthProvider";
import { can } from "../src/home/access";
import { buildProfiles, pickProfile } from "../src/home/profiles";

const flat = (id: string) => ({
  id,
  flat_user_id: `o-${id}`,
  label: id,
  relation: "owner" as const,
  lives_here: true,
  approves_visitors: true,
  sees_bills: true,
});

const me = (societies: Partial<MeSociety>[]): Me => ({
  user: { id: "u", name: "A", phone: "+919999999999", language: "en" },
  societies: societies.map((s, i) => ({ id: `s${i}`, name: "S", roles: [], flats: [], ...s })),
});

// The permissions each role gets from the server.
const ALLOWED = {
  admin: ["settings", "admins", "staff", "people", "see_people", "requests", "see_requests", "gate", "gate_entry", "notices", "money"],
  manager: ["staff", "people", "see_people", "requests", "see_requests", "gate", "gate_entry", "notices"],
  accountant: ["see_people", "money"],
  secretary: ["see_people", "see_requests", "notices"],
  worker: [],
  guard: ["gate_entry"],
};
const role = (r: keyof typeof ALLOWED, block_id: string | null = null) => ({
  role_id: r,
  role: r,
  block_id,
  permissions: ALLOWED[r],
});
const kinds = (m: Me) => buildProfiles(m).map((p) => p.kind);

describe("role-based home", () => {
  it("shows a resident one profile per flat", () => {
    expect(kinds(me([{ flats: [flat("a"), flat("b")] }]))).toEqual(["resident", "resident"]);
  });

  it("gives a person with several roles a choice, including guard + resident", () => {
    const m = me([{ flats: [flat("a")], roles: [role("admin"), role("secretary", "b1")] }]);
    expect(kinds(m)).toEqual(["resident", "office", "secretary"]);
    expect(pickProfile(buildProfiles(m), "s0:office")?.kind).toBe("office");
    // A saved choice that no longer exists, for example from an older version of the app.
    expect(pickProfile(buildProfiles(m), "s0:treasurer")?.kind).toBe("resident");

    const guardResident = me([{ flats: [flat("a")], roles: [role("guard")] }]);
    expect(kinds(guardResident)).toEqual(["resident", "guard"]);
  });

  it("makes profiles from what each role may do", () => {
    expect(kinds(me([{ roles: [role("admin")] }]))).toEqual(["office"]);
    expect(kinds(me([{ roles: [role("manager")] }]))).toEqual(["office"]);
    expect(kinds(me([{ roles: [role("worker")] }]))).toEqual(["worker"]);
    expect(kinds(me([{ roles: [role("guard")] }]))).toEqual(["guard"]);
    expect(kinds(me([{ roles: [role("accountant")] }]))).toEqual(["accountant"]);
    expect(kinds(me([{ roles: [role("accountant"), role("manager")] }]))).toEqual(["office"]);
    expect(kinds(me([{ roles: [role("secretary", "b1")] }]))).toEqual(["secretary"]);
    expect(kinds(me([{}]))).toEqual([]);
  });

  it("keeps a block role's permissions to its block", () => {
    const m = me([{ roles: [role("secretary", "b1")] }]);
    expect(can(m, "s0", "notices", "b1")).toBe(true);
    expect(can(m, "s0", "notices", "b2")).toBe(false);
    expect(can(m, "s0", "notices")).toBe(false);
    expect(can(me([{ roles: [role("manager")] }]), "s0", "notices", "b2")).toBe(true);
    expect(can(me([{ roles: [role("manager")] }]), "s0", "gate_entry")).toBe(true);
    expect(can(me([{ roles: [role("guard")] }]), "s0", "gate_entry")).toBe(true);
    expect(can(me([{ roles: [role("guard")] }]), "s0", "gate")).toBe(false);
    expect(can(me([{ roles: [role("manager")] }]), "s0", "money")).toBe(false);
    expect(can(m, "other", "notices", "b1")).toBe(false);
    expect(can(undefined, "s0", "notices")).toBe(false);
  });

  it("reads phone numbers however they are typed", () => {
    for (const typed of ["9999999999", "+91 99999 99999", "099999-99999", "919999999999"])
      expect(toIndianPhone(typed)).toBe("+919999999999");
    expect(toIndianPhone("12345")).toBeNull();
  });
});
