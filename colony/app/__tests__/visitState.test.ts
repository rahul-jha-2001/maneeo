import type { VisitOut } from "../src/api/types";
import { fromServer, gateLists, pollDelay } from "../src/gate/visitState";
import { needsAnswer, needsCheck } from "../src/home/visits";
import { START, visitOut } from "./support/gate";

describe("visits on the gate phone", () => {
  const waiting = fromServer(visitOut());
  const inside = fromServer(visitOut({ status: "inside" }, { decision: "approved" }));

  it("asks often while someone waits, and to notice that the internet is back", () => {
    expect(pollDelay([], true, START)).toBe(20000);
    expect(pollDelay([waiting], true, START)).toBe(3000);
    expect(pollDelay([inside], true, START)).toBe(20000);
    expect(pollDelay([fromServer(visitOut({}, { decision: "no_response" }))], true, START)).toBe(20000);
    expect(pollDelay([], false, START)).toBe(5000);
  });

  it("keeps someone inside on the list however long ago they came", () => {
    expect(gateLists([inside], START + 40 * 3600_000).inside).toHaveLength(1);
    expect(gateLists([waiting], START).waiting).toHaveLength(1);
  });
});

const flat = {
  id: "flat-1",
  flat_user_id: "o",
  label: "B-203",
  relation: "owner" as const,
  lives_here: true,
  approves_visitors: true,
  sees_bills: true,
};

const visit = (row: Partial<VisitOut["flats"][number]> = {}) => visitOut({}, row);

describe("visit state for a resident", () => {
  it("asks an approver while the guard waits", () => {
    expect(needsAnswer(visit(), flat, START)).toBe(true);
    expect(needsAnswer(visit({ decision: "no_response" }), flat, START)).toBe(true);
    expect(needsAnswer(visit({ decision: "approved" }), flat, START)).toBe(false);
    expect(needsAnswer(visit(), { ...flat, approves_visitors: false }, START)).toBe(false);
    expect(needsAnswer(visit(), flat, START + 2 * 3600_000)).toBe(false);
    expect(fromServer(visit()).status).toBe("waiting");
  });

  it("asks who lives there about a phone approval, once", () => {
    const phone = { decision: "approved", decided_via: "phone_call" } as const;
    expect(needsCheck(visit(phone), flat)).toBe(true);
    expect(needsCheck(visit({ ...phone, resident_check: "confirmed" }), flat)).toBe(false);
    expect(needsCheck(visit(phone), { ...flat, lives_here: false })).toBe(false);
    expect(needsCheck(visit({ decision: "approved", decided_via: "app" }), flat)).toBe(false);
  });
});
