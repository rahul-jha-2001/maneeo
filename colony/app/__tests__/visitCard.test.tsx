import { createElement } from "react";

import type { VisitOut } from "../src/api/types";
import { VisitCard } from "../src/features/VisitCard";
import "../src/i18n";
import { render } from "./support/render";

const mockMutateAsync = jest.fn(async () => ({}));

jest.mock("expo-router", () => ({ router: { push: jest.fn() } }));
jest.mock("../src/session", () => ({ api: jest.fn() }));
jest.mock("../src/features/api", () => ({
  useSend: () => ({ mutateAsync: mockMutateAsync, error: null }),
}));
jest.mock("../src/ui/useNow", () => ({ useNow: () => Date.parse("2026-12-28T10:00:30Z") }));

const flat = {
  id: "f0",
  flat_user_id: "fu-1",
  label: "A-101",
  relation: "owner" as const,
  lives_here: true,
  approves_visitors: true,
  sees_bills: true,
};

const visit = (
  patch: Partial<VisitOut> = {},
  ...decisions: ("pending" | "approved" | "refused" | "no_response")[]
) =>
  ({
    id: "v",
    kind: "guest",
    status: "waiting",
    visitor_name: "Ravi",
    vehicle_number: null,
    company: null,
    party_size: 1,
    photo: null,
    gate_name: "Main Gate",
    arrived_at: "2026-12-28T10:00:00Z",
    asked_at: "2026-12-28T10:00:00Z",
    expires_at: "2026-12-28T10:05:00Z",
    entered_at: null,
    left_at: null,
    call_from: "2026-12-28T10:01:00Z",
    flats: decisions.map((decision, i) => ({
      flat_id: `f${i}`,
      label: `A-10${i + 1}`,
      decision,
      decided_via: null,
      decided_by: null,
      decided_by_user_id: null,
      decided_at: null,
      resident_check: null,
    })),
    ...patch,
  }) as VisitOut;

const lines = async (v: VisitOut) =>
  (await render(createElement(VisitCard, { societyId: "s1", visit: v, flat: null }))).text().split("\n");

beforeEach(() => {
  mockMutateAsync.mockClear();
});

it("always names the flat the visitor came for", async () => {
  expect(await lines(visit({}, "pending"))).toContain("A-101");
  expect(await lines(visit({}, "approved"))).toContain("A-101: Approved");
  const two = await lines(visit({}, "pending", "refused"));
  expect(two).toContain("A-101: Waiting");
  expect(two).toContain("A-102: Refused");
});

it("shows words for expired, turned away, and asked again", async () => {
  expect(await lines(visit({ status: "expired" }, "no_response"))).toContain("No answer");
  expect(await lines(visit({ status: "turned_away" }, "pending"))).toContain("Went away");
  const askedAgainLines = await lines(
    visit({ asked_at: "2026-12-28T10:06:00Z", expires_at: "2026-12-28T10:11:00Z" }, "pending"),
  );
  expect(askedAgainLines.some((line) => line.startsWith("Asked again"))).toBe(true);
});

it("allows Approve and Refuse on the visit card while waiting", async () => {
  const page = await render(
    createElement(VisitCard, { societyId: "s1", visit: visit({}, "pending"), flat }),
  );
  expect(page.pressable("Approve")).toBeDefined();
  expect(page.pressable("Refuse")).toBeDefined();
  await page.press("Approve");
  expect(mockMutateAsync).toHaveBeenCalledWith("approved");
});
