import type { VisitOut } from "../src/api/types";
import { applyEvent, fromServer, gateLists, pollDelay, shiftList, type LocalVisit } from "../src/gate/visitState";
import { needsAnswer, needsCheck } from "../src/home/visits";
import { arrival, START } from "./support/gate";

const at = new Date(START).toISOString();
const event = (patch: object) => ({
  id: "e",
  device_seq: 1,
  shift_id: "s",
  visit_id: "v1",
  occurred_at: at,
  kind: "arrived" as const,
  ...patch,
});
const arrived = (flats = ["flat-1", "flat-2"]) => applyEvent(null, event(arrival("v1", flats)));
const answer = (v: LocalVisit, flat: string, kind: "approved" | "refused" | "no_response") =>
  applyEvent(v, event({ kind, flat_id: flat }));

describe("visit state on the gate phone", () => {
  it("is approved when any flat says yes, refused only when all say no", () => {
    expect(answer(arrived(), "flat-1", "approved").status).toBe("approved");
    const one = answer(arrived(), "flat-1", "refused");
    expect(one.status).toBe("waiting");
    expect(answer(one, "flat-2", "refused").status).toBe("refused");
  });

  it("lets nobody in without an approval, and nobody leaves who is not inside", () => {
    expect(() => applyEvent(arrived(), event({ kind: "entered" }))).toThrow();
    expect(() => applyEvent(answer(arrived(), "flat-1", "approved"), event({ kind: "left" }))).toThrow();
  });

  it("keeps the first answer, but takes one after no answer", () => {
    const silent = answer(arrived(), "flat-1", "no_response");
    const yes = answer(silent, "flat-1", "approved");
    expect(yes.status).toBe("approved");
    expect(() => answer(yes, "flat-1", "refused")).toThrow();
  });

  it("goes from inside to left", () => {
    const inside = applyEvent(answer(arrived(), "flat-1", "approved"), event({ kind: "entered" }));
    expect(inside.status).toBe("inside");
    expect(applyEvent(inside, event({ kind: "left" })).status).toBe("left");
  });

  it("is approved at once with a pass", () => {
    const draft = arrival("v1");
    const visit = applyEvent(null, event({ ...draft, visit: { ...draft.visit, pass_id: "p" } }));
    expect(visit.status).toBe("approved");
  });

  it("polls every 3 seconds only while someone is waiting", () => {
    expect(pollDelay([], START)).toBe(20000);
    expect(pollDelay([arrived()], START)).toBe(3000);
    expect(pollDelay([answer(arrived(), "flat-1", "approved")], START)).toBe(20000);
    const silent = answer(answer(arrived(), "flat-1", "no_response"), "flat-2", "no_response");
    expect(pollDelay([silent], START)).toBe(20000);
  });

  it("keeps someone inside on the list however long ago they came", () => {
    const inside = applyEvent(answer(arrived(), "flat-1", "approved"), event({ kind: "entered" }));
    expect(gateLists([inside], START + 40 * 3600_000).inside).toHaveLength(1);
    expect(gateLists([arrived()], START).waiting).toHaveLength(1);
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

const visit = (row: Partial<VisitOut["flats"][number]> = {}): VisitOut => ({
  id: "v1",
  kind: "guest",
  status: "waiting",
  visitor_name: "Amit",
  vehicle_number: null,
  company: null,
  party_size: 1,
  photo: null,
  gate_name: "Main Gate",
  arrived_at: at,
  entered_at: null,
  left_at: null,
  answer_by: null,
  flats: [
    {
      flat_id: "flat-1",
      label: "B-203",
      decision: "pending",
      decided_via: null,
      decided_by: null,
      decided_by_user_id: null,
      decided_at: null,
      resident_check: null,
      ...row,
    },
  ],
});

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

describe("this shift's entries", () => {
  const visit = (id: string, hour: number, patch: Partial<LocalVisit> = {}): LocalVisit => ({
    ...arrived(),
    id,
    arrivedAt: new Date(START + hour * 3600_000).toISOString(),
    ...patch,
  });
  const since = new Date(START).toISOString();
  it("adds entries not sent yet and prefers the phone's newer steps", () => {
    const left = new Date(START + 2 * 3600_000).toISOString();
    const list = shiftList(
      [visit("sent", 1), visit("only-server", 0)],
      [visit("sent", 1, { leftAt: left }), visit("unsent", 3), visit("yesterday", -20), visit("let-out", -5, { leftAt: left })],
      since,
    );
    expect(list.map((v) => v.id)).toEqual(["unsent", "sent", "only-server", "let-out"]);
    expect(list[1]!.leftAt).toBe(left);
  });
});
