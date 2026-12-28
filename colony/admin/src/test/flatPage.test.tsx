import { screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import type { Schemas } from "../api/types";
import { openAt } from "./render";
import { base, S, serve, SOCIETY } from "./server";

const person: Schemas["FlatUserOut"] = {
  id: "fu1",
  flat_id: "f1",
  user_id: "u8",
  name: "Sunita",
  phone: null,
  relation: "maid",
  lives_here: false,
  approves_visitors: false,
  sees_bills: false,
  pays_bills: false,
  starts_on: "2026-01-01",
  ends_on: null,
  status: "active",
  has_joined: false,
};

it("shows a flat without its parking and household help", async () => {
  serve({
    ...base(["manager"]),
    [`GET ${S}/flats/f1`]: {
      id: "f1",
      label: "203",
      number: "203",
      is_active: true,
      people: [person],
      vehicles: [],
      parking: [{ id: "p1", number: "B1", kind: "car", is_active: true, flat: null }],
    },
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/flats/f1`);
  expect(await screen.findByRole("heading", { name: "Vehicles" })).toBeVisible();
  expect(screen.queryByText("Sunita")).not.toBeInTheDocument();
  expect(screen.queryByText("B1")).not.toBeInTheDocument();
  await user.click(screen.getByRole("button", { name: "Add person" }));
  const relation = within(screen.getByRole("dialog")).getByLabelText("Relation");
  expect(within(relation).getAllByRole("option")).toHaveLength(3);
});
