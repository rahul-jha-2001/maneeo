import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import type { Schemas } from "../api/types";
import { openAt } from "./render";
import { base, S, serve, SOCIETY } from "./server";

// Skipped while the parking page is left out of the website.
const slot: Schemas["ParkingSlotOut"] = {
  id: "p1",
  number: "B1",
  kind: "car",
  is_active: true,
  flat: { id: "f1", label: "203" },
};
const flats = [{ id: "f1", label: "203" }, { id: "f2", label: "204" }];

async function edit() {
  const sent = serve({
    ...base(["manager"]),
    [`GET ${S}/parking-slots`]: [slot],
    [`GET ${S}/flats`]: flats,
    [`PATCH ${S}/parking-slots/p1`]: slot,
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/parking`);
  await user.click(await screen.findByRole("button", { name: "Edit B1" }));
  const dialog = within(screen.getByRole("dialog"));
  await dialog.findByLabelText("Slot number");
  const save = async () => {
    await user.click(dialog.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
    return sent.find((s) => s.method === "PATCH")?.body;
  };
  return { user, dialog, save };
}

it.skip("gives a slot to another flat", async () => {
  const { user, dialog, save } = await edit();
  await user.selectOptions(dialog.getByLabelText("Flat"), "f2");
  expect(await save()).toEqual({ number: "B1", kind: "car", flat_id: "f2", is_active: true });
});

it.skip("frees a slot", async () => {
  const { user, dialog, save } = await edit();
  await user.selectOptions(dialog.getByLabelText("Flat"), "");
  expect(await save()).toEqual({ number: "B1", kind: "car", flat_id: null, is_active: true });
});

it.skip("frees a slot taken out of use, and says so", async () => {
  const { user, dialog, save } = await edit();
  await user.click(dialog.getByRole("checkbox", { name: "Out of use" }));
  expect(dialog.getByText("This frees it from its flat.")).toBeVisible();
  expect(await save()).toMatchObject({ flat_id: null, is_active: false });
});
