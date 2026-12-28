import { createElement } from "react";

import type { VisitOut } from "../src/api/types";
import { VisitCard } from "../src/features/VisitCard";
import "../src/i18n";
import { render } from "./support/render";

jest.mock("expo-router", () => ({ router: { push: jest.fn() } }));
jest.mock("../src/session", () => ({ api: jest.fn() }));
jest.mock("../src/features/api", () => ({ useSend: () => ({ error: null }) }));
jest.mock("../src/ui/useNow", () => ({ useNow: () => Date.parse("2026-12-28T10:00:30Z") }));

const visit = (...decisions: string[]) =>
  ({
    id: "v",
    kind: "guest",
    status: "waiting",
    visitor_name: "Ravi",
    party_size: 1,
    gate_name: "Main Gate",
    arrived_at: "2026-12-28T10:00:00Z",
    flats: decisions.map((decision, i) => ({ flat_id: `f${i}`, label: `A-10${i + 1}`, decision, decided_by: null })),
  }) as unknown as VisitOut;
const lines = async (v: VisitOut) =>
  (await render(createElement(VisitCard, { societyId: "s1", visit: v, flat: null }))).text().split("\n");

it("always names the flat the visitor came for", async () => {
  expect(await lines(visit("pending"))).toContain("A-101");
  expect(await lines(visit("approved"))).toContain("A-101: Approved");
  const two = await lines(visit("pending", "refused"));
  expect(two).toContain("A-101: Waiting");
  expect(two).toContain("A-102: Refused");
});
