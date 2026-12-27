import { screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import { openAt } from "./render";
import { apiError, base, S, serve, SOCIETY } from "./server";

const lists = {
  [`GET ${S}/flats`]: [{ id: "f1", label: "B-203", is_active: true }],
  [`GET ${S}/categories`]: [{ id: "c1", name: "Plumbing", is_active: true }],
  [`GET ${S}/requests`]: { items: [], next_before: null },
};

it("logs a request for a caller, and a second press sends the same id", async () => {
  const sent = serve({
    ...base(["manager"]),
    ...lists,
    [`POST ${S}/requests`]: () => apiError(503, "server_error"),
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/requests`);
  await user.click(await screen.findByRole("button", { name: "New request" }));
  await screen.findByRole("option", { name: "B-203" });
  await user.selectOptions(screen.getByLabelText("Flat"), "common");
  const dialog = screen.getByRole("dialog");
  const save = screen.getByRole("button", { name: "Save request" });
  await user.type(screen.getByLabelText("What is wrong"), "Lift is stuck");
  await user.click(save);
  expect(screen.getByLabelText("Where exactly")).toBeInvalid();

  await user.type(screen.getByLabelText("Where exactly"), "Block A lift");
  await user.selectOptions(within(dialog).getByLabelText("Category"), "c1");
  await user.click(save);
  await screen.findByRole("alert");
  await user.click(save);
  const posts = sent.filter((s) => s.method === "POST" && s.path === `${S}/requests`);
  expect(posts).toHaveLength(2);
  expect(posts[0]?.body).toMatchObject({
    flat_id: null,
    location_note: "Block A lift",
    category_id: "c1",
    title: "Lift is stuck",
    priority: "normal",
  });
  expect(posts[1]?.body).toEqual(posts[0]?.body);
});

it("is not offered to a secretary", async () => {
  serve({ ...base(["secretary"]), ...lists });
  openAt(`/p/${SOCIETY}/requests`);
  await screen.findByRole("heading", { name: "Requests" });
  expect(screen.queryByRole("button", { name: "New request" })).not.toBeInTheDocument();
});
