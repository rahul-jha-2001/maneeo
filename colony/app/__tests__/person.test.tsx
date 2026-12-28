import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";

import type { PersonOut } from "../src/api/types";
import Person from "../src/app/(app)/person/[id]";
import "../src/i18n";

let mockPerson: PersonOut;

jest.mock("expo-router", () => ({
  router: {},
  useLocalSearchParams: () => ({ id: "u1", societyId: "s1" }),
}));
jest.mock("../src/features/api", () => ({
  useGet: () => ({ data: mockPerson, isPending: false, error: null, refetch: () => undefined }),
}));
jest.mock("../src/session", () => ({
  useProfiles: () => ({
    me: { user: { id: "me" }, societies: [{ id: "s1", roles: [{ role_id: "r", permissions: ["see_people"] }] }] },
  }),
}));
jest.mock("../src/features/RequestCard", () => ({ statusTone: () => undefined }));
jest.mock("../src/features/TopBar", () => ({ Header: ({ title }: { title: string }) => title }));
jest.mock("../src/ui", () => {
  const show = ({ children, label }: { children?: React.ReactNode; label?: string }) => [label, " ", children];
  const names = ["Body", "Button", "Card", "Chip", "Loadable", "Muted", "Row", "Screen", "Strong", "Title"];
  return Object.fromEntries(names.map((n) => [n, show]));
});

const page = (patch: Partial<PersonOut> = {}): string => {
  mockPerson = {
    id: "u1",
    name: "Sunita",
    phone: null,
    has_joined: true,
    can_edit: false,
    flats: [],
    roles: [],
    gate_code: null,
    requests: [], attendance: null,
    ...patch,
  };
  return renderToStaticMarkup(createElement(Person));
};

describe("a person's page", () => {
  it("leaves out what the viewer was not given", () => {
    const text = page();
    expect(text).toContain("Sunita");
    for (const hidden of ["Call", "Jobs", "Flats", "Requests", "Gate code", "Has not logged in yet", "Days came"])
      expect(text).not.toContain(hidden);
  });

  it("shows what was given", () => {
    const text = page({
      phone: "+919999999999",
      has_joined: false,
      roles: [{ role_id: "r", role: "worker", block: null, starts_on: "2026-12-01", ends_on: null }],
      flats: [
        { flat_user_id: "f", flat_id: "1", label: "B-203", relation: "cook", lives_here: false, pays_bills: false, starts_on: "2026-12-01", ends_on: null },
      ],
      attendance: { month: "2026-12", days_came: 21 },
      gate_code: { id: "g", code: "4321", is_active: true },
      requests: [{ id: "q", number: 7, title: "Tap leaks", status: "queued", part: "raised", created_at: "2026-12-01T00:00:00Z" }],
    });
    for (const shown of ["+919999999999", "Call", "Worker", "B-203", "Cook", "Gate code: 4321", "Tap leaks", "Has not logged in yet", "Days came this month: 21"])
      expect(text).toContain(shown);
  });
});
