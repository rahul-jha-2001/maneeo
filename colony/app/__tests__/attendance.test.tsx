import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";

import type { AttendanceRow, Me } from "../src/api/types";
import Attendance from "../src/app/(app)/attendance";
import { attendanceBody, indiaDay } from "../src/features/attendance";
import "../src/i18n";

let mockRows: AttendanceRow[];
let mockPermissions: string[];

jest.mock("expo-router", () => ({ router: {}, useLocalSearchParams: () => ({ societyId: "s1" }) }));
jest.mock("../src/features/api", () => ({
  useGet: () => ({ data: mockRows, refetch: () => undefined }),
  useSend: () => ({ error: null }),
}));
jest.mock("../src/features/TopBar", () => ({ Header: () => null }));
jest.mock("../src/session", () => ({
  useProfiles: () => ({
    me: {
      user: { id: "me" },
      societies: [{ id: "s1", roles: [{ role_id: "r", permissions: mockPermissions }], flats: [] }],
    } as unknown as Me,
  }),
}));
jest.mock("../src/ui", () => {
  const show = ({ children, label }: { children?: React.ReactNode; label?: string }) => [label, " ", children];
  const names = ["Body", "Button", "Card", "ErrorText", "Loadable", "Muted", "Row", "Screen", "Strong"];
  return Object.fromEntries(names.map((n) => [n, show]));
});

const row = (patch: Partial<AttendanceRow> = {}): AttendanceRow => ({
  role_id: "r1",
  user_id: "u1",
  name: "Ramesh",
  role: "guard",
  came_at: null,
  left_at: null,
  note: null,
  marked_by: null,
  ...patch,
});

const came = "2026-12-28T03:30:00Z";
const later = "2026-12-28T12:00:00Z";

describe("attendance", () => {
  it("keeps came_at and note when someone leaves", () => {
    const saved = row({ came_at: came, note: "Came by bus" });
    expect(attendanceBody(saved, "left", later)).toEqual({ came_at: came, left_at: later, note: "Came by bus" });
  });

  it("takes back one tap at a time and keeps the note", () => {
    const saved = row({ came_at: came, left_at: later, note: "n" });
    expect(attendanceBody(saved, "undo", later)).toEqual({ came_at: came, left_at: null, note: "n" });
    expect(attendanceBody(row({ came_at: came, note: "n" }), "undo", later)).toEqual({
      came_at: null,
      left_at: null,
      note: "n",
    });
  });

  it("uses the day in India, also just after midnight there", () => {
    expect(indiaDay(Date.parse("2026-12-31T18:29:59Z"))).toBe("2026-12-31");
    expect(indiaDay(Date.parse("2026-12-31T18:30:00Z"))).toBe("2027-01-01");
  });

  it("gives no buttons on the own row, except to an admin", () => {
    mockRows = [row({ user_id: "me" })];
    mockPermissions = ["staff"];
    expect(renderToStaticMarkup(createElement(Attendance))).not.toContain("Came");
    mockPermissions = ["staff", "admins"];
    expect(renderToStaticMarkup(createElement(Attendance))).toContain("Came");
    mockRows = [row()];
    mockPermissions = ["staff"];
    expect(renderToStaticMarkup(createElement(Attendance))).toContain("Came");
  });
});
