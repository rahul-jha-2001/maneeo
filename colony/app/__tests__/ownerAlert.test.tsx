import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { act, createElement } from "react";
import { AccessibilityInfo, Alert } from "react-native";

import { ApiError, resetClockOffset, type Request } from "../src/api/client";
import type { MeFlat, VisitOut } from "../src/api/types";
import { WaitingVisitors } from "../src/features/ResidentHome";
import "../src/i18n";
import { START, visitOut } from "./support/gate";
import { render } from "./support/render";

let mockNow = START;
let mockItems: VisitOut[] = [];
let mockDecideHandler: (body: unknown) => Promise<unknown> = async () => ({});

jest.mock("../src/ui/useNow", () => ({ useNow: () => mockNow }));
jest.mock("../src/session", () => ({
  api: async (path: string, req?: Request) => {
    if (path.includes("/visits?") || path.endsWith("/visits")) {
      return { items: mockItems, next_before: null };
    }
    if (path.endsWith("/decision")) {
      return mockDecideHandler(req?.body);
    }
    return {};
  },
}));

const flat1: MeFlat = {
  id: "flat-1",
  flat_user_id: "fu-1",
  label: "A-101",
  relation: "owner",
  lives_here: true,
  approves_visitors: true,
  sees_bills: true,
};

const flat2: MeFlat = {
  id: "flat-2",
  flat_user_id: "fu-2",
  label: "B-203",
  relation: "owner",
  lives_here: true,
  approves_visitors: true,
  sees_bills: true,
};

const cleanups: (() => Promise<void>)[] = [];

async function renderAlert(flats = [flat1]) {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false, gcTime: 0 } },
  });
  const element = (key = 0) =>
    createElement(
      QueryClientProvider,
      { client },
      createElement(WaitingVisitors, { societyId: "s1", flats, key }),
    );
  const page = await render(element(0));
  await act(async () => {
    await new Promise((r) => setTimeout(r, 0));
  });
  cleanups.push(async () => {
    await page.unmount();
    client.clear();
  });
  return {
    client,
    page,
    rerenderSame: async () => {
      await page.rerender(element(0));
    },
  };
}

beforeEach(() => {
  mockNow = START;
  mockItems = [];
  resetClockOffset();
  mockDecideHandler = async () => ({});
});

afterEach(async () => {
  while (cleanups.length) {
    await cleanups.pop()!();
  }
});

describe("owner waiting visitor alert", () => {
  it("shows Delivery from company, countdown, announces at arrival and 1 minute, and removes card at 0:00", async () => {
    const announce = jest.spyOn(AccessibilityInfo, "announceForAccessibility").mockImplementation(() => {});
    const alertSpy = jest.spyOn(Alert, "alert");
    mockItems = [
      visitOut(
        {
          id: "v-swiggy",
          kind: "delivery",
          company: "Swiggy",
          visitor_name: "Ravi",
          expires_at: new Date(START + 252_000).toISOString(),
        },
        { flat_id: "flat-1", label: "A-101" },
      ),
    ];

    const { page, rerenderSame } = await renderAlert([flat1]);
    expect(page.text()).toContain("Delivery from Swiggy");
    expect(page.text()).toContain("4:12 left");
    expect(announce).toHaveBeenCalledTimes(1);
    expect(announce).toHaveBeenCalledWith("Visitor waiting: Delivery from Swiggy");

    // Crossing under 1 minute announces once
    announce.mockClear();
    mockNow = START + 200_000;
    await rerenderSame();
    expect(page.text()).toContain("0:52 left");
    expect(announce).toHaveBeenCalledTimes(1);
    expect(announce).toHaveBeenCalledWith("One minute left for Delivery from Swiggy");

    // Next second under 1 minute does not announce again
    announce.mockClear();
    mockNow = START + 201_000;
    await rerenderSame();
    expect(page.text()).toContain("0:51 left");
    expect(announce).not.toHaveBeenCalled();

    // Countdown reaching 0 removes card from Home automatically
    mockNow = START + 252_000;
    await rerenderSame();
    expect(page.text()).not.toContain("Delivery from Swiggy");

    expect(alertSpy).not.toHaveBeenCalled();
    announce.mockRestore();
    alertSpy.mockRestore();
  });

  it("shows one short outcome line after refusing without confirmation", async () => {
    const alertSpy = jest.spyOn(Alert, "alert");
    mockItems = [
      visitOut(
        { id: "v-1", kind: "delivery", company: "Swiggy", expires_at: new Date(START + 120_000).toISOString() },
        { flat_id: "flat-1", label: "A-101" },
      ),
    ];
    mockDecideHandler = async () => {
      mockItems = [];
      return {};
    };
    const { page } = await renderAlert([flat1]);
    await page.press("Refuse");
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(alertSpy).not.toHaveBeenCalled();
    expect(page.text()).toContain("Refused Delivery from Swiggy.");
    alertSpy.mockRestore();
  });

  it("handles late answer (request_expired) and removes the card on refresh", async () => {
    mockItems = [
      visitOut(
        { id: "v-late", visitor_name: "Kiran", expires_at: new Date(START + 10_000).toISOString() },
        { flat_id: "flat-1", label: "A-101" },
      ),
    ];
    mockDecideHandler = async () => {
      mockItems = [{ ...mockItems[0]!, status: "expired" }];
      throw new ApiError(409, "request_expired", "Expired");
    };
    const { page } = await renderAlert([flat1]);
    await page.press("Approve");
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(page.text()).toContain("This request has ended. The guard can ask again.");
    expect(page.text()).not.toContain("Kiran");
  });

  it("shows the soonest-ending visitor when two are waiting, with a button to open the second", async () => {
    mockItems = [
      visitOut(
        { id: "v-later", visitor_name: "Later Guest", expires_at: new Date(START + 240_000).toISOString() },
        { flat_id: "flat-1", label: "A-101" },
      ),
      visitOut(
        { id: "v-soon", visitor_name: "Soon Guest", expires_at: new Date(START + 60_000).toISOString() },
        { flat_id: "flat-1", label: "A-101" },
      ),
    ];
    const { page } = await renderAlert([flat1]);
    expect(page.text()).toContain("Soon Guest");
    expect(page.text()).not.toContain("Later Guest");
    await page.press("1 more waiting");
    expect(page.text()).toContain("Later Guest");
  });

  it("shows a waiting visitor for a second flat with the flat label", async () => {
    mockItems = [
      visitOut(
        { id: "v-second", visitor_name: "Courier", expires_at: new Date(START + 180_000).toISOString() },
        { flat_id: "flat-2", label: "B-203" },
      ),
    ];
    const { page } = await renderAlert([flat1, flat2]);
    expect(page.text()).toContain("B-203");
    expect(page.text()).toContain("Courier");
  });
});
