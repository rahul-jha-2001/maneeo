import { act, createElement } from "react";

import Notifications from "../src/app/(app)/notifications";
import { gatePalette } from "../src/features/gateTheme";
import { OfficeHome } from "../src/features/StaffHome";
import { NavBar } from "../src/features/TopBar";
import { answered } from "../src/gate/visitState";
import "../src/i18n";
import { dark, light } from "../src/ui/theme";
import { START, visitOut } from "./support/gate";
import { render } from "./support/render";

const mockPush = jest.fn();
const mockApi = jest.fn(async (_path: string) => ({}));
let mockPermissions: string[] = [];

jest.mock("expo-router", () => ({
  router: { push: (href: unknown) => mockPush(href), back: jest.fn(), canGoBack: () => true },
  usePathname: () => "/",
}));
jest.mock("@tanstack/react-query", () => ({
  useQueryClient: () => ({ invalidateQueries: async () => {} }),
  useQuery: () => ({ data: [] }),
}));
jest.mock("../src/push", () => ({ parseLink: () => ({ screen: "notice", id: "n1", societyId: "s1" }) }));
jest.mock("../src/features/api", () => ({
  useGet: () => ({ data: undefined, isPending: false, error: null, refetch: jest.fn() }),
  usePages: () => ({
    items: [
      {
        id: "a1",
        society_id: "s1",
        title: "Water off",
        body: "At 4",
        read_at: null,
        created_at: "2026-12-28T10:00:00Z",
        link: {},
      },
    ],
    isPending: false,
    error: null,
    refetch: jest.fn(),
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

beforeEach(() => {
  mockPush.mockClear();
  mockApi.mockClear();
});

it("gives staff a bar, with the register for whoever may see the gate", async () => {
  mockPermissions = [];
  expect((await render(createElement(NavBar))).text()).toBe("Home\nChat\nMe");
  mockPermissions = ["gate"];
  expect((await render(createElement(NavBar))).text()).toBe("Home\nRegister\nChat\nMe");
});

it("shows Gate entry row on office home only when user has gate_entry permission", async () => {
  mockPermissions = ["requests"];
  const withoutGate = await render(createElement(OfficeHome, { societyId: "s1" }));
  expect(withoutGate.pressable(/Gate entry/)).toBeUndefined();

  mockPermissions = ["requests", "gate", "gate_entry"];
  const withGate = await render(createElement(OfficeHome, { societyId: "s1" }));
  await withGate.press("Gate entry");
  expect(mockPush).toHaveBeenCalledWith({ pathname: "/gate", params: { societyId: "s1" } });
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

it("vibrates only when a waiting visitor is answered in the app", () => {
  const was = (status: "waiting" | "approved" | "expired") => new Map([["v1", status]]);
  const appApproved = visitOut(
    { id: "v1", status: "approved", arrived_at: new Date(START).toISOString() },
    { decided_via: "app", decided_by: "Asha" },
  );
  const appRefused = visitOut(
    { id: "v1", status: "refused" },
    { decided_via: "app", decided_by: "Asha" },
  );
  const phoneApproved = visitOut(
    { id: "v1", status: "approved" },
    { decided_via: "phone_call", decided_by: null },
  );
  expect(answered(was("waiting"), [appApproved])).toBe(true);
  expect(answered(was("expired"), [appApproved])).toBe(true);
  expect(answered(was("waiting"), [appRefused])).toBe(true);
  expect(answered(was("approved"), [appApproved])).toBe(false);
  expect(answered(new Map(), [appApproved])).toBe(false);
  expect(answered(was("waiting"), [phoneApproved])).toBe(false);
});
