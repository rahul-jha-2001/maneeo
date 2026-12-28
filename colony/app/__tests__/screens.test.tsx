import { act, createElement } from "react";
import { Alert, BackHandler } from "react-native";

import Notifications from "../src/app/(app)/notifications";
import Entry from "../src/app/gate/entry";
import ShiftEntries from "../src/app/gate/shift";
import { gatePalette } from "../src/features/gateTheme";
import { NavBar } from "../src/features/TopBar";
import { answered, type LocalVisit, type VisitStatus } from "../src/gate/visitState";
import "../src/i18n";
import { dark, light } from "../src/ui/theme";
import { render } from "./support/render";

const mockPush = jest.fn();
const mockApi = jest.fn(async (path: string) => ({}));
const mockEndShift = jest.fn(async () => {});
let mockPermissions: string[] = [];

jest.mock("expo-router", () => ({
  router: { push: (href: unknown) => mockPush(href), back: jest.fn(), canGoBack: () => true },
  useLocalSearchParams: () => ({ kind: "guest" }),
  usePathname: () => "/",
}));
jest.mock("expo-crypto", () => ({ randomUUID: () => "new-id" }));
jest.mock("@tanstack/react-query", () => ({
  useQueryClient: () => ({ invalidateQueries: async () => {} }),
  useQuery: () => ({ data: [] }),
}));
jest.mock("../src/push", () => ({ parseLink: () => ({ screen: "notice", id: "n1", societyId: "s1" }) }));
jest.mock("../src/features/VisitorCamera", () => ({ VisitorPhoto: () => null }));
jest.mock("../src/features/api", () => ({
  usePages: () => ({
    items: [{ id: "a1", society_id: "s1", title: "Water off", body: "At 4", read_at: null, created_at: "2026-12-28T10:00:00Z", link: {} }],
    isPending: false,
    error: null,
  }),
  useSend: () => ({ error: null }),
}));
jest.mock("../src/session", () => ({
  api: (path: string) => mockApi(path),
  useProfiles: () => ({
    me: { user: { id: "me" }, societies: [{ id: "s1", roles: [{ permissions: mockPermissions }], flats: [] }] },
    profile: { kind: "worker", societyId: "s1" },
  }),
}));
jest.mock("../src/gate/context", () => ({
  useGate: () => ({
    engine: { endShift: mockEndShift, shiftVisits: async () => [], record: async () => {} },
    state: {
      data: { flats: [{ id: "f1", label: "B-203", resident_names: ["Asha"], can_ask_in_app: true }] },
      shift: null,
      online: true,
    },
  }),
}));

it("gives staff a bar, with the register for whoever may see the gate", async () => {
  mockPermissions = [];
  expect((await render(createElement(NavBar))).text()).toBe("Home\nChat\nMe");
  mockPermissions = ["gate"];
  expect((await render(createElement(NavBar))).text()).toBe("Home\nRegister\nChat\nMe");
});

it("keeps the entry when the phone's Back is used on the second step", async () => {
  const listen = jest.spyOn(BackHandler, "addEventListener");
  const page = await render(createElement(Entry));
  await page.type("Flat number or name", "203");
  await page.press("B-203  Asha");
  // One flat is enough to go on.
  expect(page.field("Visitor name")).toBeDefined();
  await page.type("Visitor name", "Suresh");
  let handled: boolean | null | undefined;
  await act(async () => {
    handled = listen.mock.calls.at(-1)![1]({} as never);
  });
  expect(handled).toBe(true);
  expect(page.field("Flat number or name")).toBeDefined();
  expect(page.pressable("B-203 ✕")).toBeDefined();
  await page.press("Next");
  expect(page.field("Visitor name")!.props.value).toBe("Suresh");
  listen.mockRestore();
});

it("asks before ending a shift", async () => {
  const alert = jest.spyOn(Alert, "alert").mockImplementation(() => {});
  const page = await render(createElement(ShiftEntries));
  await page.press("End shift");
  expect(mockEndShift).not.toHaveBeenCalled();
  await act(async () => alert.mock.calls[0]![2]![1]!.onPress!());
  expect(mockEndShift).toHaveBeenCalled();
  alert.mockRestore();
});

it("marks an alert as read, and opens it even when that fails", async () => {
  mockApi.mockRejectedValueOnce(new Error("offline"));
  const page = await render(createElement(Notifications));
  await act(async () => page.pressable(/Water off/)!.props.onClick({}));
  expect(mockApi).toHaveBeenCalledWith("/api/me/notifications/a1/read");
  expect(mockPush).toHaveBeenCalledWith({ pathname: "/notices/[id]", params: { id: "n1", societyId: "s1" } });
});

it("is day from 6:00 to 18:00 on Auto, and as chosen otherwise", () => {
  const at = (hour: number, minute = 0) => new Date(2026, 11, 28, hour, minute).getTime();
  expect(gatePalette("auto", at(5, 59))).toBe(dark);
  expect(gatePalette("auto", at(6))).toBe(light);
  expect(gatePalette("auto", at(17, 59))).toBe(light);
  expect(gatePalette("auto", at(18))).toBe(dark);
  expect(gatePalette("day", at(23))).toBe(light);
  expect(gatePalette("night", at(12))).toBe(dark);
});

it("vibrates only when a waiting visitor is answered", () => {
  const visit = (status: VisitStatus, decidedBy: string | null = "Asha") =>
    ({ id: "v", status, flats: [{ flatId: "f1", decidedBy }] }) as unknown as LocalVisit;
  const was = (status: VisitStatus) => new Map([["v", status]]);
  expect(answered(was("waiting"), [visit("approved")])).toBe(true);
  expect(answered(was("waiting"), [visit("refused")])).toBe(true);
  expect(answered(was("waiting"), [visit("waiting")])).toBe(false);
  expect(answered(was("approved"), [visit("approved")])).toBe(false);
  // Already answered when the app started.
  expect(answered(new Map(), [visit("approved")])).toBe(false);
  // The guard's own record of a phone call.
  expect(answered(was("waiting"), [visit("approved", null)])).toBe(false);
});
