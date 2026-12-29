import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";

import type { Schemas } from "../api/types";
import { openAt } from "./render";
import { base, S, serve, SOCIETY } from "./server";

const guardWithoutPhone: Schemas["SocietyRoleOut"] = {
  id: "sr1",
  user_id: "u9",
  name: "Raju",
  phone: null,
  has_joined: false,
  role: "guard",
  block_id: null,
};

const guardPerson: Schemas["PersonOut"] = {
  id: "u9",
  name: "Raju",
  phone: null,
  has_joined: false,
  can_edit: true,
  flats: [],
  roles: [{ role_id: "sr1", role: "guard", block: null, starts_on: "2026-12-01", ends_on: null }],
  gate_code: null,
  requests: [],
  attendance: null,
};

describe("staff guards", () => {
  it("requires a phone number for guards with a login hint and no PIN", async () => {
    let members: Schemas["SocietyRoleOut"][] = [];
    const sent = serve({
      ...base(["manager"]),
      [`GET ${S}/society-roles`]: () => members,
      [`GET ${S}/blocks`]: [],
      [`GET ${S}/workers`]: [],
      [`GET ${S}/categories`]: [],
      [`POST ${S}/society-roles`]: () => {
        const created: Schemas["SocietyRoleOut"] = {
          id: "sr2",
          user_id: "u10",
          name: "Mohan",
          phone: "+919000000010",
          has_joined: false,
          role: "guard",
          block_id: null,
        };
        members = [created];
        return created;
      },
    });
    const user = userEvent.setup();
    openAt(`/p/${SOCIETY}/staff`);
    await user.click(await screen.findByRole("button", { name: "Add staff" }));
    const dialog = within(screen.getByRole("dialog"));
    await user.type(dialog.getByLabelText("Name"), "Mohan");
    await user.selectOptions(dialog.getByLabelText("Role"), "guard");
    expect(dialog.queryByLabelText(/PIN/i)).not.toBeInTheDocument();
    expect(dialog.getByLabelText("Phone number")).toHaveAccessibleDescription(
      "They log in to the app with this number",
    );

    await user.click(dialog.getByRole("button", { name: "Add" }));
    expect(await dialog.findByText("Enter a 10-digit mobile number.")).toBeVisible();
    expect(sent.some((s) => s.method === "POST" && s.path === `${S}/society-roles`)).toBe(false);

    await user.type(dialog.getByLabelText("Phone number"), "9000000010");
    await user.click(dialog.getByRole("button", { name: "Add" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
    expect(sent.find((s) => s.method === "POST" && s.path === `${S}/society-roles`)?.body).toEqual({
      name: "Mohan",
      role: "guard",
      phone: "+919000000010",
      block_id: null,
    });
  });

  it("links a guard without a phone number to their person page to add one", async () => {
    let person = guardPerson;
    const sent = serve({
      ...base(["manager"]),
      [`GET ${S}/society-roles`]: [guardWithoutPhone],
      [`GET ${S}/blocks`]: [],
      [`GET ${S}/workers`]: [],
      [`GET ${S}/categories`]: [],
      [`GET ${S}/people/u9`]: () => person,
      [`PATCH ${S}/people/u9`]: () => {
        person = { ...person, phone: "+919000000099" };
        return person;
      },
    });
    const user = userEvent.setup();
    openAt(`/p/${SOCIETY}/staff`);
    expect(await screen.findByText("Raju")).toBeVisible();
    expect(screen.queryByRole("button", { name: /Set PIN/i })).not.toBeInTheDocument();

    const link = screen.getByRole("link", { name: /Add a phone number to let them log in/ });
    expect(link).toHaveAttribute("href", `/p/${SOCIETY}/people/u9`);
    await user.click(link);
    expect(await screen.findByRole("heading", { name: "Raju" })).toBeVisible();
    await user.click(screen.getByRole("button", { name: "Edit" }));
    const dialog = within(screen.getByRole("dialog"));
    await user.type(dialog.getByLabelText("Phone number"), "9000000099");
    await user.click(dialog.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
    expect(sent.find((s) => s.method === "PATCH" && s.path === `${S}/people/u9`)?.body).toEqual({
      name: "Raju",
      phone: "+919000000099",
    });
  });
});
