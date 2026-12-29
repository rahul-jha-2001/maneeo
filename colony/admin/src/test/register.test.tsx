import { act, fireEvent, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, describe, expect, it, vi } from "vitest";

import type { Schemas } from "../api/types";
import { openAt } from "./render";
import { base, S, serve, SOCIETY } from "./server";

const row: Schemas["RegisterRow"] = {
  id: "v1",
  kind: "guest",
  status: "inside",
  visitor_name: "Amit",
  vehicle_number: null,
  company: null,
  party_size: 1,
  photo: null,
  gate_name: "Main Gate",
  arrived_at: "2026-12-27T04:00:00Z",
  asked_at: "2026-12-27T04:00:00Z",
  expires_at: "2026-12-27T04:05:00Z",
  entered_at: "2026-12-27T04:01:00Z",
  left_at: null,
  call_from: null,
  flats: [
    {
      flat_id: "f1",
      label: "B-203",
      decision: "approved",
      decided_via: "phone_call",
      decided_by: "Ramesh",
      decided_by_user_id: null,
      decided_at: null,
      resident_check: null,
    },
  ],
  guard_name: "Ramesh",
  guard_user_id: "u9",
  details_removed: false,
  flags: ["phone_approval", "still_inside"],
};

function open() {
  const sent = serve({
    ...base(["manager"]),
    [`GET ${S}/flats`]: [],
    [`GET ${S}/register`]: { items: [row] },
  });
  openAt(`/p/${SOCIETY}/gate?flagged=true`);
  return sent;
}

const lists = (sent: { path: string; search: URLSearchParams }[]) =>
  sent.filter((s) => s.path === `${S}/register`);

describe("register flags", () => {
  it("writes each flag and what it means in words", async () => {
    const sent = open();
    expect(await screen.findByText("Approved by phone")).toBeVisible();
    expect(screen.getByText(/The guard phoned the resident/)).toBeVisible();
    expect(screen.getByText("Still inside")).toBeVisible();
    expect(screen.getByText(/no exit was recorded/)).toBeVisible();
    expect(lists(sent)[0]?.search.get("flagged")).toBe("true");
  });

  it("shows the vehicle in its own column, and a dash without one", async () => {
    serve({
      ...base(["manager"]),
      [`GET ${S}/flats`]: [],
      [`GET ${S}/register`]: { items: [row, { ...row, id: "v2", vehicle_number: "MP09AB1234" }] },
    });
    openAt(`/p/${SOCIETY}/gate`);
    expect(await screen.findByRole("columnheader", { name: "Vehicle" })).toBeVisible();
    expect(screen.getByRole("cell", { name: "MP09AB1234" })).toBeVisible();
    expect(screen.getByRole("cell", { name: "–" })).toBeVisible();
  });

  it("sends the To day as the end, not as a page mark", async () => {
    const sent = serve({
      ...base(["manager"]),
      [`GET ${S}/flats`]: [],
      [`GET ${S}/register`]: { items: [row] },
    });
    openAt(`/p/${SOCIETY}/gate?to=2026-12-27`);
    await screen.findByText("Amit");
    expect(lists(sent)[0]?.search.get("end")).toBe("2026-12-27T23:59:59.999+05:30");
    expect(lists(sent)[0]?.search.has("before")).toBe(false);
  });

  it("shows the photo in the entry, or says why there is none", async () => {
    const entry = { ...row, visitor_phone: null, events: [], corrections: [] };
    const url = "http://localhost/photo.jpg";
    serve({ ...base(["manager"]), [`GET ${S}/register/v1`]: { ...entry, photo: { id: "p1", url } } });
    openAt(`/p/${SOCIETY}/gate/v1`);
    const photo = await screen.findByRole("img", { name: "Photo of the visitor" });
    expect(photo).toHaveAttribute("src", url);
    fireEvent.error(photo);
    expect(screen.getByText(/photo could not be opened/)).toBeVisible();
  });

  it("never puts a phone number in the address", async () => {
    const sent = open();
    const user = userEvent.setup();
    await screen.findByText("Amit");
    await user.type(screen.getByLabelText("Visitor, vehicle or company"), "98765 43210{Enter}");
    expect(await screen.findByText(/not by phone number/)).toBeVisible();
    expect(lists(sent).some((s) => s.search.has("q"))).toBe(false);
    expect(window.location.search).not.toContain("98765");
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it("shows No answer, Went away, and Asked again / Turned away events", async () => {
    const expiredRow: Schemas["RegisterRow"] = {
      ...row,
      id: "v-exp",
      status: "expired",
      visitor_name: "Kiran",
      entered_at: null,
      flags: [],
      flats: [
        {
          flat_id: "f1",
          label: "B-203",
          decision: "no_response",
          decided_via: null,
          decided_by: null,
          decided_by_user_id: null,
          decided_at: null,
          resident_check: null,
        },
      ],
    };
    const awayRow: Schemas["RegisterRow"] = {
      ...expiredRow,
      id: "v-away",
      status: "turned_away",
      visitor_name: "Manoj",
    };
    const detail: Schemas["RegisterDetail"] = {
      ...awayRow,
      visitor_phone: null,
      corrections: [],
      events: [
        {
          kind: "arrived",
          flat_label: null,
          by: "Ramesh",
          by_user_id: "u9",
          occurred_at: "2026-12-27T04:00:00Z",
        },
        {
          kind: "asked_again",
          flat_label: null,
          by: "Ramesh",
          by_user_id: "u9",
          occurred_at: "2026-12-27T04:06:00Z",
        },
        {
          kind: "turned_away",
          flat_label: null,
          by: "Ramesh",
          by_user_id: "u9",
          occurred_at: "2026-12-27T04:08:00Z",
        },
      ],
    };
    serve({
      ...base(["manager"]),
      [`GET ${S}/flats`]: [],
      [`GET ${S}/register`]: { items: [expiredRow, awayRow] },
      [`GET ${S}/register/v-away`]: detail,
    });
    openAt(`/p/${SOCIETY}/gate`);
    expect(await screen.findByText("No answer")).toBeVisible();
    expect(screen.getByText("Went away")).toBeVisible();

    openAt(`/p/${SOCIETY}/gate/v-away`);
    expect(await screen.findByText("Asked again")).toBeVisible();
    expect(screen.getByText("Turned away")).toBeVisible();
    expect(screen.getByText("Went away")).toBeVisible();
  });

  it("counts down waiting rows in words and stops showing waiting after 5 minutes", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    vi.setSystemTime(new Date("2026-12-27T04:00:00Z"));
    const waitingRow: Schemas["RegisterRow"] = {
      ...row,
      id: "v-wait",
      status: "waiting",
      entered_at: null,
      flags: [],
      asked_at: "2026-12-27T04:00:00Z",
      expires_at: "2026-12-27T04:05:00Z",
      call_from: "2026-12-27T04:01:00Z",
      flats: [
        {
          flat_id: "f1",
          label: "B-203",
          decision: "pending",
          decided_via: null,
          decided_by: null,
          decided_by_user_id: null,
          decided_at: null,
          resident_check: null,
        },
      ],
    };
    serve({
      ...base(["manager"]),
      [`GET ${S}/flats`]: [],
      [`GET ${S}/register`]: { items: [waitingRow] },
    });

    openAt(`/p/${SOCIETY}/gate`);
    expect(await screen.findByText("Waiting")).toBeVisible();
    expect(screen.getByText("5 minutes left")).toBeVisible();
    expect(screen.getByText("B-203: No answer yet")).toBeVisible();

    await act(async () => {
      await vi.advanceTimersByTimeAsync(4 * 60_000 + 15_000);
    });
    expect(screen.getByText("Less than a minute left")).toBeVisible();

    await act(async () => {
      await vi.advanceTimersByTimeAsync(45_000);
    });
    expect(screen.queryByText("Waiting")).not.toBeInTheDocument();
    expect(screen.getByText("No answer")).toBeVisible();
    expect(screen.getByText("B-203: Did not answer")).toBeVisible();
  });

  it("counts down a waiting entry on the detail page and flips at expiry", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    vi.setSystemTime(new Date("2026-12-27T04:02:00Z"));
    const waitingDetail: Schemas["RegisterDetail"] = {
      ...row,
      id: "v-wait",
      status: "waiting",
      entered_at: null,
      flags: [],
      asked_at: "2026-12-27T04:00:00Z",
      expires_at: "2026-12-27T04:05:00Z",
      call_from: "2026-12-27T04:01:00Z",
      visitor_phone: null,
      events: [],
      corrections: [],
      flats: [
        {
          flat_id: "f1",
          label: "B-203",
          decision: "pending",
          decided_via: null,
          decided_by: null,
          decided_by_user_id: null,
          decided_at: null,
          resident_check: null,
        },
      ],
    };
    serve({
      ...base(["manager"]),
      [`GET ${S}/register/v-wait`]: waitingDetail,
    });
    openAt(`/p/${SOCIETY}/gate/v-wait`);
    expect(await screen.findByText("Waiting")).toBeVisible();
    expect(screen.getByText("3 minutes left")).toBeVisible();
    await act(async () => {
      await vi.advanceTimersByTimeAsync(3 * 60_000);
    });
    expect(screen.queryByText("Waiting")).not.toBeInTheDocument();
    expect(screen.getByText("No answer")).toBeVisible();
  });
});
