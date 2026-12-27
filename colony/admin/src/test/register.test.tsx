import { screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";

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
  entered_at: "2026-12-27T04:01:00Z",
  left_at: null,
  answer_by: null,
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
  received_at: "2026-12-27T04:00:00Z",
  details_removed: false,
  flags: ["phone_approval", "pin_not_verified"],
};

function open() {
  const sent = serve({
    ...base(["manager"]),
    [`GET ${S}/flats`]: [],
    [`GET ${S}/register`]: { items: [row] },
    [`GET ${S}/register/gaps`]: [],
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
    expect(screen.getByText("PIN not checked")).toBeVisible();
    expect(screen.getByText(/started without a PIN check/)).toBeVisible();
    expect(lists(sent)[0]?.search.get("flagged")).toBe("true");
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
});
