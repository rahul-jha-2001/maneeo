import type { Me, MeSociety } from "../src/api/types";
import { toIndianPhone } from "../src/auth/AuthProvider";
import { buildProfiles, pickProfile } from "../src/home/profiles";

const flat = (id: string) => ({
  id,
  occupancy_id: `o-${id}`,
  label: id,
  relation: "owner" as const,
  lives_here: true,
  approves_visitors: true,
  sees_bills: true,
});

const me = (societies: Partial<MeSociety>[], organizations: Me["organizations"] = []): Me => ({
  user: { id: "u", name: "A", phone: "+919999999999", language: "en" },
  organizations,
  societies: societies.map((s, i) => ({ id: `s${i}`, name: "S", roles: [], flats: [], ...s })),
});

const role = (r: MeSociety["roles"][number]["role"]) => ({ membership_id: r, role: r });
const kinds = (m: Me) => buildProfiles(m).map((p) => p.kind);

describe("role-based home", () => {
  it("shows a resident one profile per flat", () => {
    expect(kinds(me([{ flats: [flat("a"), flat("b")] }]))).toEqual(["resident", "resident"]);
  });

  it("gives a person with several roles a choice", () => {
    const m = me([{ flats: [flat("a")], roles: [role("admin"), role("secretary")] }]);
    expect(kinds(m)).toEqual(["resident", "office", "secretary"]);
    expect(pickProfile(buildProfiles(m), "s0:office")?.kind).toBe("office");
    expect(pickProfile(buildProfiles(m), "gone")?.kind).toBe("resident");
  });

  it("maps manager, worker and guard", () => {
    expect(kinds(me([{ roles: [role("manager")] }]))).toEqual(["office"]);
    expect(kinds(me([{ roles: [role("worker")] }]))).toEqual(["worker"]);
    expect(kinds(me([{ roles: [role("guard")] }]))).toEqual(["guard"]);
    expect(kinds(me([{ roles: [role("treasurer")] }]))).toEqual(["treasurer"]);
  });

  it("gives a builder owner the office view, a viewer nothing", () => {
    const org = (r: "owner" | "viewer") => [{ id: "o", name: "B", role: r }];
    expect(kinds(me([{}], org("owner")))).toEqual(["office"]);
    expect(kinds(me([{}], org("viewer")))).toEqual([]);
  });

  it("reads phone numbers however they are typed", () => {
    for (const typed of ["9999999999", "+91 99999 99999", "099999-99999", "919999999999"])
      expect(toIndianPhone(typed)).toBe("+919999999999");
    expect(toIndianPhone("12345")).toBeNull();
  });
});
