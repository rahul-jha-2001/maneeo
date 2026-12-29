import type { VisitOut } from "../src/api/types";
import {
  answered,
  canAskVisitAgain,
  canCallVisit,
  effectiveStatus,
  filterInside,
  gateLists,
} from "../src/gate/visitState";
import { needsAnswer, needsCheck } from "../src/home/visits";
import { gateFlat, START, visitOut } from "./support/gate";

const iso = (ms: number) => new Date(ms).toISOString();

describe("visits at the gate", () => {
  it("sorts waiting: approved, refused in the last 15 minutes, waiting nearest-to-ending, then expired", () => {
    const approved = visitOut({ id: "app", status: "approved", arrived_at: iso(START - 20_000) });
    const waitingLater = visitOut({ id: "w2", status: "waiting", expires_at: iso(START + 250_000) });
    const waitingSooner = visitOut({ id: "w1", status: "waiting", expires_at: iso(START + 40_000) });
    const expired = visitOut({ id: "exp", status: "waiting", expires_at: iso(START - 1_000) });
    const refusedRecent = visitOut(
      { id: "ref-new", status: "refused", arrived_at: iso(START - 10_000) },
      { decision: "refused", decided_at: iso(START - 10_000) },
    );
    const refusedOld = visitOut(
      { id: "ref-old", status: "refused", arrived_at: iso(START - 2 * 3600_000) },
      { decision: "refused", decided_at: iso(START - 2 * 3600_000) },
    );
    const left = visitOut({ id: "left", status: "left" });

    const { waiting } = gateLists(
      [refusedOld, left, waitingLater, refusedRecent, expired, approved, waitingSooner],
      START,
    );
    expect(waiting.map((v) => v.id)).toEqual(["app", "ref-new", "w1", "w2", "exp"]);
  });

  it("sorts inside visitors longest inside first and filters by flat, name, company or vehicle", () => {
    const first = visitOut({
      id: "i1",
      status: "inside",
      entered_at: iso(START - 600_000),
      visitor_name: "Ravi",
      vehicle_number: "KA01AB1234",
    });
    const second = visitOut({
      id: "i2",
      status: "inside",
      entered_at: iso(START - 120_000),
      visitor_name: null,
      company: "Swiggy",
    }, { label: "A-101" });

    const { inside } = gateLists([second, first], START);
    expect(inside.map((v) => v.id)).toEqual(["i1", "i2"]);
    expect(filterInside(inside, "ka01").map((v) => v.id)).toEqual(["i1"]);
    expect(filterInside(inside, "swiggy").map((v) => v.id)).toEqual(["i2"]);
    expect(filterInside(inside, "101").map((v) => v.id)).toEqual(["i2"]);
  });

  it("treats waiting visits past expires_at as expired", () => {
    const visit = visitOut({ status: "waiting", expires_at: iso(START + 300_000) });
    expect(effectiveStatus(visit, START + 299_000)).toBe("waiting");
    expect(effectiveStatus(visit, START + 300_000)).toBe("expired");
  });

  it("allows calling when call_from has passed, flat cannot use app, or visit expired", () => {
    const appFlat = gateFlat({ id: "f1", can_ask_in_app: true });
    const noAppFlat = gateFlat({ id: "f2", can_ask_in_app: false });
    const flats = new Map([
      ["f1", appFlat],
      ["f2", noAppFlat],
    ]);

    const freshApp = visitOut(
      { call_from: iso(START + 60_000), expires_at: iso(START + 300_000) },
      { flat_id: "f1" },
    );
    expect(canCallVisit(freshApp, flats, START + 30_000)).toBe(false);
    expect(canCallVisit(freshApp, flats, START + 60_000)).toBe(true);

    const freshNoApp = visitOut(
      { call_from: iso(START + 60_000), expires_at: iso(START + 300_000) },
      { flat_id: "f2" },
    );
    expect(canCallVisit(freshNoApp, flats, START)).toBe(true);
  });

  it("offers Ask again only when it ran out and someone in the flat can answer in the app", () => {
    const flats = new Map([
      ["f1", gateFlat({ id: "f1", can_ask_in_app: true })],
      ["f2", gateFlat({ id: "f2", can_ask_in_app: false })],
    ]);
    const times = { expires_at: iso(START + 300_000) };
    expect(canAskVisitAgain(visitOut(times, { flat_id: "f1" }), flats, START)).toBe(false);
    expect(canAskVisitAgain(visitOut(times, { flat_id: "f1" }), flats, START + 300_000)).toBe(true);
    expect(canAskVisitAgain(visitOut(times, { flat_id: "f2" }), flats, START + 300_000)).toBe(false);
  });

  it("detects app answers for vibration and screen-reader feedback", () => {
    const was = new Map<string, VisitOut["status"]>([["v1", "waiting"]]);
    expect(
      answered(was, [
        visitOut({ id: "v1", status: "approved" }, { decided_via: "app", decided_by: "Asha" }),
      ]),
    ).toBe(true);
    expect(
      answered(was, [
        visitOut({ id: "v1", status: "approved" }, { decided_via: "phone_call", decided_by: null }),
      ]),
    ).toBe(false);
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

const visit = (
  patch: Partial<VisitOut> = {},
  row: Partial<VisitOut["flats"][number]> = {},
) => visitOut(patch, row);

describe("visit state for a resident", () => {
  it("asks an approver while pending and before 5-minute expires_at", () => {
    expect(needsAnswer(visit(), flat, START)).toBe(true);
    expect(needsAnswer(visit({ status: "approved" }), flat, START)).toBe(true);
    expect(needsAnswer(visit({ status: "inside" }), flat, START)).toBe(true);
    expect(needsAnswer(visit({}, { decision: "no_response" }), flat, START)).toBe(false);
    expect(needsAnswer(visit({}, { decision: "approved" }), flat, START)).toBe(false);
    expect(needsAnswer(visit(), { ...flat, approves_visitors: false }, START)).toBe(false);
    // Never after 5 minutes (expires_at).
    expect(needsAnswer(visit(), flat, START + 300_000)).toBe(false);
    expect(needsAnswer(visit({ status: "turned_away" }), flat, START)).toBe(false);
    expect(needsAnswer(visit({ status: "left" }), flat, START)).toBe(false);
  });

  it("asks who lives there about a phone approval, once", () => {
    const phone = { decision: "approved", decided_via: "phone_call" } as const;
    expect(needsCheck(visit({}, phone), flat)).toBe(true);
    expect(needsCheck(visit({}, { ...phone, resident_check: "confirmed" }), flat)).toBe(false);
    expect(needsCheck(visit({}, phone), { ...flat, lives_here: false })).toBe(false);
    expect(needsCheck(visit({}, { decision: "approved", decided_via: "app" }), flat)).toBe(false);
  });
});
