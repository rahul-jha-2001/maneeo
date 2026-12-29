import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { act, createElement, type ReactElement } from "react";
import { Alert, BackHandler, Linking } from "react-native";

import { ApiError, NetworkError, type Request } from "../src/api/client";
import type { Me } from "../src/api/types";
import Home from "../src/app/(app)/index";
import Code from "../src/app/gate/code";
import Entry from "../src/app/gate/entry";
import GateVisit from "../src/app/gate/visit/[id]";
import { GateHomeScreen } from "../src/features/GateHomeScreen";
import { resetGateOnline } from "../src/gate/queries";
import "../src/i18n";
import { gateDesk, gateFlat, START, visitOut } from "./support/gate";
import { render } from "./support/render";

const mockPush = jest.fn();
const mockReplace = jest.fn();
const mockBack = jest.fn();
let mockParams: Record<string, string> = { societyId: "s1" };
let mockNow = START;
let mockUuidSeq = 0;

let mockMe: Me = {
  user: { id: "u1", name: "Ramesh", phone: "+919999999999", language: "en" as const },
  societies: [
    {
      id: "s1",
      name: "Green Acres",
      roles: [{ role_id: "r1", role: "guard" as const, block_id: null, permissions: ["gate_entry"] }],
      flats: [],
    },
  ],
};
let mockProfileKey: string | null = null;
const mockSetProfileKey = jest.fn((k: string) => {
  mockProfileKey = k;
});

const mockApiCalls: { path: string; request?: Request }[] = [];
let mockApiHandler: (path: string, request?: Request) => Promise<unknown> = async () => ({});

jest.mock("expo-router", () => ({
  router: {
    push: (href: unknown) => mockPush(href),
    replace: (href: unknown) => mockReplace(href),
    back: () => mockBack(),
    canGoBack: () => true,
  },
  useLocalSearchParams: () => mockParams,
  usePathname: () => "/",
}));
jest.mock("expo-crypto", () => ({
  randomUUID: () => `uuid-${(mockUuidSeq += 1)}`,
}));
jest.mock("expo-keep-awake", () => ({ useKeepAwake: jest.fn() }));
jest.mock("../src/ui/useNow", () => ({ useNow: () => mockNow }));
jest.mock("../src/gate/photos", () => ({
  shrink: async (uri: string) => uri,
  photoForm: () => new FormData(),
}));
jest.mock("expo-camera", () => ({
  useCameraPermissions: () => [{ granted: true }, async () => ({ granted: true })],
  CameraView: () => null,
}));
jest.mock("../src/features/VisitorCamera", () => {
  const React = require("react");
  const actual = jest.requireActual("../src/features/VisitorCamera");
  const { Button } = require("../src/ui");
  return {
    ...actual,
    VisitorCamera: ({ onCaptured, online }: { onCaptured: (u: string) => void; online?: boolean }) =>
      React.createElement(Button, {
        big: true,
        disabled: online === false,
        label: "Take photo",
        onPress: () => onCaptured("file://visitor.jpg"),
      }),
  };
});
jest.mock("../src/session", () => {
  const { buildProfiles, pickProfile } = require("../src/home/profiles");
  return {
    api: (path: string, request?: Request) => {
      mockApiCalls.push({ path, request });
      return mockApiHandler(path, request);
    },
    useProfiles: () => {
      const profiles = buildProfiles(mockMe);
      return {
        me: mockMe,
        profiles,
        profile: pickProfile(profiles, mockProfileKey),
      };
    },
    useSession: () => ({
      setProfileKey: mockSetProfileKey,
    }),
  };
});

const cleanups: (() => Promise<void>)[] = [];

async function flush() {
  await act(async () => {
    await new Promise((r) => setTimeout(r, 0));
  });
}

async function renderGate(element: ReactElement) {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false, gcTime: 0 } },
  });
  const page = await render(createElement(QueryClientProvider, { client }, element));
  await flush();
  await flush();
  cleanups.push(async () => {
    await page.unmount();
    client.clear();
  });
  return { client, page };
}

function isDisabled(node: { props: Record<string, unknown> } | undefined): boolean {
  const state = node?.props.accessibilityState as { disabled?: boolean } | undefined;
  return Boolean(node?.props.disabled || node?.props["aria-disabled"] || state?.disabled);
}

beforeEach(() => {
  mockPush.mockClear();
  mockReplace.mockClear();
  mockBack.mockClear();
  mockSetProfileKey.mockClear();
  mockApiCalls.length = 0;
  mockUuidSeq = 0;
  mockNow = START;
  mockParams = { societyId: "s1" };
  mockProfileKey = null;
  resetGateOnline();
  mockMe = {
    user: { id: "u1", name: "Ramesh", phone: "+919999999999", language: "en" as const },
    societies: [
      {
        id: "s1",
        name: "Green Acres",
        roles: [{ role_id: "r1", role: "guard" as const, block_id: null, permissions: ["gate_entry"] }],
        flats: [],
      },
    ],
  };
});

afterEach(async () => {
  while (cleanups.length) {
    await cleanups.pop()!();
  }
});

describe("guard role and home screens", () => {
  it("opens straight into the gate for a guard-only user, and shows Start shift with 1 gate pre-selected", async () => {
    const desk = gateDesk({ shift: null });
    mockApiHandler = async (path) => {
      if (path.endsWith("/gate/desk")) return desk;
      if (path.endsWith("/gate/shifts")) return { ...gateDesk().shift, id: "uuid-1" };
      return [];
    };
    const { page } = await renderGate(createElement(Home));
    expect(page.text()).toContain("Hello Ramesh");
    expect(page.text()).toContain("Main Gate");
    await page.press("Start shift");
    expect(mockApiCalls.some((c) => c.path === "/api/societies/s1/gate/shifts")).toBe(true);
    expect(page.pressable("New entry")).toBeDefined();
    expect(page.pressable("Code")).toBeDefined();
  });

  it("lets a guard who also lives in the society switch hats", async () => {
    mockMe = {
      ...mockMe,
      societies: [
        {
          id: "s1",
          name: "Green Acres",
          roles: [{ role_id: "r1", role: "guard" as const, block_id: null, permissions: ["gate_entry"] }],
          flats: [
            {
              id: "f1",
              flat_user_id: "fu1",
              label: "A-101",
              relation: "owner" as const,
              lives_here: true,
              approves_visitors: true,
              sees_bills: true,
            },
          ],
        },
      ],
    };
    mockProfileKey = "s1:guard";
    mockApiHandler = async (path) => {
      if (path.endsWith("/gate/desk")) return gateDesk();
      return [];
    };
    const { page } = await renderGate(createElement(Home));
    await page.press("Change");
    expect(page.pressable("Green Acres · A-101")).toBeDefined();
    await page.press("Green Acres · A-101");
    expect(mockSetProfileKey).toHaveBeenCalledWith("s1:f1");
  });

  it("shows offline banner and disables gate actions when offline", async () => {
    const desk = gateDesk();
    const waitingVisit = visitOut({ id: "v1", status: "approved" });
    let failVisits = false;
    mockApiHandler = async (path) => {
      if (failVisits) throw new NetworkError("network");
      if (path.endsWith("/gate/desk")) return desk;
      if (path.endsWith("/gate/visits")) return [waitingVisit];
      return [];
    };
    const { client, page } = await renderGate(createElement(GateHomeScreen, { societyId: "s1" }));
    expect(page.pressable("New entry")!.props.disabled).toBeFalsy();

    failVisits = true;
    await act(async () => {
      await client.invalidateQueries({ queryKey: ["gate-visits", "s1"] });
    });
    await flush();
    expect(page.text()).toContain("No internet");
    expect(isDisabled(page.pressable("New entry"))).toBe(true);
    expect(isDisabled(page.pressable("Code"))).toBe(true);
    expect(isDisabled(page.pressable("Let in"))).toBe(true);
  });

  it("shows confirmation line after Let in and Left, and search box on Inside when > 8", async () => {
    const insideVisits = Array.from({ length: 9 }, (_, i) =>
      visitOut(
        {
          id: `in-${i}`,
          status: "inside",
          visitor_name: `Person ${i}`,
          entered_at: new Date(START - (9 - i) * 60_000).toISOString(),
        },
        { flat_id: `f-${i}`, label: `A-10${i}` },
      ),
    );
    const approvedVisit = visitOut({ id: "v-app", status: "approved", visitor_name: "Kiran" });
    mockApiHandler = async (path) => {
      if (path.endsWith("/gate/desk")) return gateDesk();
      if (path.endsWith("/gate/visits")) return [approvedVisit, ...insideVisits];
      if (path.endsWith("/enter")) return { ...approvedVisit, status: "inside", entered_at: new Date(START).toISOString() };
      if (path.endsWith("/leave")) return { ...insideVisits[0]!, status: "left", left_at: new Date(START).toISOString() };
      return [];
    };
    const { page } = await renderGate(createElement(GateHomeScreen, { societyId: "s1" }));

    await page.press("Let in");
    expect(page.text()).toContain("Kiran is in");

    await page.press("Inside (9)");
    expect(page.field("Search flat, name or vehicle")).toBeDefined();
    await page.type("Search flat, name or vehicle", "Person 0");
    expect(page.text()).toContain("Person 0");
    expect(page.text()).not.toContain("Person 1");
    await page.press("Left");
    expect(page.text()).toContain("Person 0 has left");
  });

  it("asks before ending shift from the gate menu", async () => {
    const alert = jest.spyOn(Alert, "alert").mockImplementation(() => {});
    mockApiHandler = async (path) => {
      if (path.endsWith("/gate/desk")) return gateDesk();
      return [];
    };
    const { page } = await renderGate(createElement(GateHomeScreen, { societyId: "s1" }));
    await page.press("Menu");
    await page.press("End shift");
    expect(mockApiCalls.some((c) => c.path.endsWith("/end"))).toBe(false);
    await act(async () => alert.mock.calls[0]![2]![1]!.onPress!());
    expect(mockApiCalls.some((c) => c.path === "/api/societies/s1/gate/shifts/shift-1/end")).toBe(true);
    alert.mockRestore();
  });
});

describe("4 guard flows", () => {
  it("1. New entry: collapsible steps, known visitor without overwriting, and retry reuses same visitId and photoId", async () => {
    const desk = gateDesk({
      flats: [
        gateFlat({ id: "flat-a", label: "A-101", resident_names: ["Ravi"], can_ask_in_app: true }),
        gateFlat({ id: "flat-b", label: "B-203", resident_names: ["Asha"], can_ask_in_app: false }),
      ],
    });
    let loseAnswer = true;
    const savedBodies: Record<string, unknown>[] = [];
    mockApiHandler = async (path, req) => {
      if (path.endsWith("/gate/desk")) return desk;
      if (path.endsWith("/blocks")) {
        return [
          { id: "b1", name: "A", sort_order: 1 },
          { id: "b2", name: "B", sort_order: 2 },
        ];
      }
      if (path.includes("/files")) return { id: "photo-99", url: "/photo-99.jpg" };
      if (path.includes("/gate/known-visitor")) {
        return { visitor_name: "Ravi", company: "Swiggy", vehicle_number: "KA01AB1234" };
      }
      if (path.endsWith("/gate/visits") && req?.method === "POST") {
        savedBodies.push(req.body as Record<string, unknown>);
        if (loseAnswer) {
          loseAnswer = false;
          throw new NetworkError("network");
        }
        return visitOut({ id: (req.body as { id: string }).id, status: "waiting" });
      }
      return [];
    };

    const { client, page } = await renderGate(createElement(Entry));

    // Initially missing type
    expect(isDisabled(page.pressable("Choose visitor type"))).toBe(true);
    await page.press("Delivery");

    // Block chips + number-pad search
    await page.press("A");
    await page.type("Flat number", "101");
    await page.press("A-101Ravi");

    // Photo step opened -> tap Take photo -> collapses & opens Details while uploading in background
    await page.press("Take photo");
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(page.text()).toContain("Saved");

    // Phone lookup offers known visitor, does NOT overwrite what was typed
    await page.type("Visitor name", "Custom Name");
    await page.type("Phone number", "9876543210");
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(page.text()).toContain("Ravi, Swiggy, KA01AB1234 came before. Use this?");
    await page.press("Use this");
    expect(page.field("Visitor name")!.props.value).toBe("Custom Name");
    expect(page.field("Vehicle number")!.props.value).toBe("KA01AB1234");

    // Footer names the flat: Ask A-101
    await page.press("Ask A-101");
    expect(mockReplace).not.toHaveBeenCalled();
    expect(page.text()).toContain("No internet");

    // Once internet returns on the next poll, Ask A-101 re-enables and retries with the same ids
    await act(async () => {
      await client.refetchQueries({ queryKey: ["gate-desk", "s1"] });
    });
    await flush();
    await page.press("Ask A-101");
    expect(savedBodies).toHaveLength(2);
    expect(savedBodies[0]!.id).toBe(savedBodies[1]!.id);
    expect(savedBodies[0]!.photo_id).toBe("photo-99");
    expect(savedBodies[1]!.photo_id).toBe("photo-99");
    expect(mockReplace).toHaveBeenCalledWith({
      pathname: "/gate/visit/[id]",
      params: { id: savedBodies[0]!.id, societyId: "s1" },
    });
  });

  it("1b. New entry for flat without app says Save and call and tells the visit page to dial; dirty back asks first", async () => {
    const alert = jest.spyOn(Alert, "alert").mockImplementation(() => {});
    const listen = jest.spyOn(BackHandler, "addEventListener");
    const desk = gateDesk({
      flats: [gateFlat({ id: "flat-noapp", label: "C-301", resident_names: ["Meera"], can_ask_in_app: false })],
    });
    mockApiHandler = async (path, req) => {
      if (path.endsWith("/gate/desk")) return desk;
      if (path.endsWith("/blocks")) return [];
      if (path.includes("/files")) return { id: "photo-1", url: "/p.jpg" };
      if (path.endsWith("/gate/visits") && req?.method === "POST") {
        return visitOut({ id: (req.body as { id: string }).id, status: "waiting" });
      }
      return [];
    };

    const { page } = await renderGate(createElement(Entry));
    await page.press("Guest");
    await act(async () => {
      listen.mock.calls.at(-1)![1]({} as never);
    });
    expect(alert).toHaveBeenCalled();

    await page.press("C-301Meera");
    await page.press("Take photo");
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    await page.press("Save and call C-301");
    expect(mockReplace).toHaveBeenCalledWith({
      pathname: "/gate/visit/[id]",
      params: { id: "uuid-1", societyId: "s1", callFlatId: "flat-noapp" },
    });
    alert.mockRestore();
    listen.mockRestore();
  });

  it("2. Ask again: expired visit on Gate Home calls ask-again", async () => {
    const expired = visitOut({
      id: "v-exp",
      status: "expired",
      expires_at: new Date(START - 5000).toISOString(),
    });
    mockApiHandler = async (path) => {
      if (path.endsWith("/gate/desk")) return gateDesk();
      if (path.endsWith("/gate/visits")) return [expired];
      if (path.endsWith("/ask-again")) {
        return {
          ...expired,
          status: "waiting",
          asked_at: new Date(START).toISOString(),
          expires_at: new Date(START + 300_000).toISOString(),
        };
      }
      return [];
    };
    const { page } = await renderGate(createElement(GateHomeScreen, { societyId: "s1" }));
    expect(page.text()).toContain("No answer");
    await page.press("Ask again");
    expect(mockApiCalls.some((c) => c.path === "/api/societies/s1/gate/visits/v-exp/ask-again")).toBe(true);
  });

  it("3. Call and phone answer on multi-flat visit page, plus Turn away confirm", async () => {
    const openUrl = jest.spyOn(Linking, "openURL").mockResolvedValue(undefined);
    const alert = jest.spyOn(Alert, "alert").mockImplementation(() => {});
    const multiVisit = visitOut({
      id: "v-multi",
      status: "waiting",
      call_from: new Date(START - 1000).toISOString(),
      flats: [
        {
          flat_id: "flat-1",
          label: "B-203",
          decision: "approved",
          decided_via: "app",
          decided_by: "Asha",
          decided_by_user_id: "u-asha",
          decided_at: new Date(START - 500).toISOString(),
          resident_check: null,
        },
        {
          flat_id: "flat-2",
          label: "A-101",
          decision: "pending",
          decided_via: null,
          decided_by: null,
          decided_by_user_id: null,
          decided_at: null,
          resident_check: null,
        },
      ],
    });
    let currentVisit = multiVisit;
    mockApiHandler = async (path, req) => {
      if (path.endsWith("/gate/desk")) return gateDesk();
      if (path.endsWith("/gate/visits")) return [currentVisit];
      if (path.endsWith("/call-number")) return { name: "Ravi", phone: "+919876543210" };
      if (path.endsWith("/phone-answer")) {
        const body = req?.body as { flat_id: string; decision: "approved" | "refused" };
        currentVisit = {
          ...currentVisit,
          flats: currentVisit.flats.map((f) =>
            f.flat_id === body.flat_id ? { ...f, decision: body.decision, decided_via: "phone_call" } : f,
          ),
        };
        return currentVisit;
      }
      if (path.endsWith("/turn-away")) {
        return { ...currentVisit, status: "turned_away" };
      }
      return [];
    };

    mockParams = { id: "v-multi", societyId: "s1" };
    const { page } = await renderGate(createElement(GateVisit));

    expect(page.text()).toContain("B-203");
    expect(page.text()).toContain("A-101");
    await page.press("Call");
    expect(openUrl).toHaveBeenCalledWith("tel:+919876543210");
    expect(page.text()).toContain("What did A-101 say?");
    await page.press("Allowed");
    expect(mockApiCalls.some((c) => c.path.endsWith("/phone-answer"))).toBe(true);

    await page.press("Turn away");
    expect(mockApiCalls.some((c) => c.path.endsWith("/turn-away"))).toBe(false);
    await act(async () => alert.mock.calls[0]![2]![1]!.onPress!());
    await flush();
    expect(mockApiCalls.some((c) => c.path.endsWith("/turn-away"))).toBe(true);
    openUrl.mockRestore();
    alert.mockRestore();
  });

  it("4. Code: ignores 4 digits, auto-looks up at 6 digits, shows plain error words, and goes to visit page if enter fails without creating a second visit", async () => {
    let codeMode: "used" | "ok" = "used";
    let createCount = 0;

    mockApiHandler = async (path, req) => {
      if (path.endsWith("/gate/desk")) return gateDesk();
      if (path.includes("/files")) return { id: "photo-code", url: "/p.jpg" };
      if (path.endsWith("/gate/codes")) {
        if (codeMode === "used") throw new ApiError(404, "pass_used", "Used");
        return {
          pass: {
            id: "pass-1",
            code: "123456",
            flat_id: "flat-1",
            visitor_name: "Neha",
            valid_from: new Date(START - 3600_000).toISOString(),
            valid_until: new Date(START + 3600_000).toISOString(),
            entries_left: 2,
          },
        };
      }
      if (path.endsWith("/gate/visits") && req?.method === "POST") {
        createCount += 1;
        return visitOut({ id: (req.body as { id: string }).id, status: "approved" });
      }
      if (path.endsWith("/enter")) {
        throw new NetworkError("network");
      }
      return [];
    };

    const { page } = await renderGate(createElement(Code));

    // 4 digits stays hidden (no lookup)
    await page.type("6-digit pass code", "1234");
    expect(mockApiCalls.some((c) => c.path.endsWith("/gate/codes"))).toBe(false);

    // 6 digits auto-looks up -> plain error for pass_used
    await page.type("6-digit pass code", "999999");
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(page.text()).toContain("This pass has already been used.");

    // Valid code -> shows details, takes photo, Let in calls arrive then enter; enter fails -> opens visit page
    codeMode = "ok";
    await page.type("6-digit pass code", "123456");
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(page.text()).toContain("B-203");
    expect(page.text()).toContain("Neha");
    expect(page.text()).toContain("2 entries left");
    await page.press("Take photo");
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    await page.press("Let in");

    expect(createCount).toBe(1);
    expect(mockReplace).toHaveBeenCalledWith({
      pathname: "/gate/visit/[id]",
      params: { id: expect.any(String), societyId: "s1" },
    });
  });
});
