import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import type { Schemas } from "../api/types";
import { openAt } from "./render";
import { apiError, base, S, serve, SOCIETY } from "./server";

const person: Schemas["PersonOut"] = {
  id: "u7",
  name: "Ravi",
  phone: "+919000000001",
  has_joined: false,
  can_edit: true,
  flats: [
    {
      flat_user_id: "fu1",
      flat_id: "f1",
      label: "B-203",
      relation: "owner",
      lives_here: true,
      pays_bills: true,
      starts_on: "2026-01-05",
      ends_on: null,
    },
  ],
  roles: [],
  gate_code: null,
  requests: [],
  attendance: null,
};

const flat = {
  id: "f1",
  block_id: null,
  label: "203",
  number: "203",
  floor: null,
  area_sqft: null,
  flat_type: null,
  is_active: true,
  residents: [{ id: "u7", name: "Ravi" }],
};

it("changes the name and number of someone who has not logged in", async () => {
  let reply: unknown = apiError(409, "phone_taken");
  const sent = serve({
    ...base(["manager"]),
    [`GET ${S}/people/u7`]: person,
    [`PATCH ${S}/people/u7`]: () => reply,
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/people/u7`);
  expect(await screen.findByRole("heading", { name: "Ravi" })).toBeVisible();
  expect(screen.getByText("Has not logged in yet")).toBeVisible();
  expect(screen.getByRole("link", { name: "B-203" })).toBeVisible();
  expect(screen.queryByRole("heading", { name: "Jobs" })).not.toBeInTheDocument();
  await user.click(screen.getByRole("button", { name: "Edit" }));
  const dialog = within(screen.getByRole("dialog"));
  await user.clear(dialog.getByLabelText("Name"));
  await user.type(dialog.getByLabelText("Name"), "Ravi Kumar");
  await user.clear(dialog.getByLabelText("Phone number"));
  await user.type(dialog.getByLabelText("Phone number"), "90000 00002");
  await user.click(dialog.getByRole("button", { name: "Save" }));
  expect(await dialog.findByText("Another person already has this phone number.")).toBeVisible();
  reply = person;
  await user.click(dialog.getByRole("button", { name: "Save" }));
  await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
  expect(sent.find((s) => s.method === "PATCH")?.body).toEqual({
    name: "Ravi Kumar",
    phone: "+919000000002",
  });
});

it("offers no edit unless the server allows it", async () => {
  serve({
    ...base(["secretary"]),
    [`GET ${S}/people/u7`]: { ...person, can_edit: false, has_joined: true, phone: null },
  });
  openAt(`/p/${SOCIETY}/people/u7`);
  expect(await screen.findByRole("heading", { name: "Ravi" })).toBeVisible();
  expect(screen.queryByRole("button", { name: "Edit" })).not.toBeInTheDocument();
  expect(screen.queryByRole("link", { name: "B-203" })).not.toBeInTheDocument();
  expect(screen.getByText("B-203")).toBeVisible();
});

it("opens a person from their name in the flats list", async () => {
  serve({
    ...base(["manager"]),
    [`GET ${S}/blocks`]: [],
    [`GET ${S}/flats`]: [flat],
    [`GET ${S}/people/u7`]: person,
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/flats`);
  await user.click(await screen.findByRole("link", { name: "Ravi" }));
  expect(await screen.findByRole("heading", { name: "Ravi" })).toBeVisible();
  expect(window.location.pathname).toBe(`/p/${SOCIETY}/people/u7`);
});

it("adds a flat in a society without blocks", async () => {
  const sent = serve({
    ...base(["manager"]),
    [`GET ${S}/blocks`]: [],
    [`GET ${S}/flats`]: [],
    [`POST ${S}/flats`]: flat,
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/flats`);
  const add = await screen.findByRole("button", { name: "Add flat" });
  await waitFor(() => expect(add).toBeEnabled());
  await user.click(add);
  const dialog = within(screen.getByRole("dialog"));
  expect(dialog.queryByLabelText("Block")).not.toBeInTheDocument();
  await user.type(dialog.getByLabelText("Flat number"), "203");
  await user.click(dialog.getByRole("button", { name: "Add" }));
  await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
  expect(sent.find((s) => s.method === "POST" && s.path === `${S}/flats`)?.body).toMatchObject({
    block_id: null,
    number: "203",
  });
});

// Skipped while the daily help page is left out of the website.
it.skip("adds household help with a kind of work, their flats and no name change later", async () => {
  const help: Schemas["DailyHelpOut"] = {
    id: "g1",
    user_id: "u8",
    name: "Sunita",
    relations: ["maid"],
    code: "1234",
    phone: null,
    is_active: true,
    flats: [{ id: "f1", label: "203" }],
    photo: null,
    inside_since: null,
  };
  const sent = serve({
    ...base(["manager"]),
    [`GET ${S}/flats`]: [flat],
    [`GET ${S}/daily-help`]: [help],
    [`POST ${S}/daily-help`]: help,
    [`PATCH ${S}/daily-help/g1`]: help,
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/daily-help`);
  expect(await screen.findByRole("link", { name: "Sunita" })).toBeVisible();
  const add = screen.getByRole("button", { name: "Add daily help" });
  await waitFor(() => expect(add).toBeEnabled());
  await user.click(add);
  let dialog = within(screen.getByRole("dialog"));
  await user.type(dialog.getByLabelText("Name"), "Kamla");
  await user.selectOptions(dialog.getByLabelText("Work"), "cook");
  await user.click(dialog.getByRole("button", { name: "Add" }));
  expect(await dialog.findByText("Choose at least one flat.")).toBeVisible();
  await user.click(dialog.getByRole("checkbox", { name: "203" }));
  await user.click(dialog.getByRole("button", { name: "Add" }));
  await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
  expect(sent.find((s) => s.method === "POST" && s.path === `${S}/daily-help`)?.body).toEqual({
    name: "Kamla",
    phone: null,
    relation: "cook",
    flat_ids: ["f1"],
  });

  await user.click(screen.getByRole("button", { name: "Edit Sunita" }));
  dialog = within(screen.getByRole("dialog"));
  expect(dialog.queryByLabelText("Name")).not.toBeInTheDocument();
  await user.click(dialog.getByRole("button", { name: "Save" }));
  await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
  expect(sent.find((s) => s.method === "PATCH")?.body).toEqual({ flat_ids: ["f1"] });
});
