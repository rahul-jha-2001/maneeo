import { screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import { openAt } from "./render";
import { apiError, base, me, S, serve, SOCIETY } from "./server";

const blocks = [
  { id: "ba", name: "A", sort_order: 1 },
  { id: "bb", name: "B", sort_order: 2 },
];
const notice = {
  id: "n1",
  title: "Water off",
  body: "From 10 to 12.",
  is_urgent: true,
  posted_by: "Asha",
  blocks: ["A"],
  published_at: "2026-12-27T06:00:00Z",
  expires_at: null,
  withdrawn_at: null,
  is_read: true,
  can_manage: true,
  photos: [],
};

it("lets a secretary post only to their own block, once", async () => {
  const mine = me(["secretary"]);
  mine.societies[0]?.roles.forEach((role) => (role.block_id = "ba"));
  const sent = serve({
    ...base(["secretary"]),
    "POST /api/auth/session": mine,
    "GET /api/me": mine,
    [`GET ${S}/blocks`]: blocks,
    [`GET ${S}/notices`]: { items: [], next_before: null },
    [`POST ${S}/notices`]: () => apiError(503, "server_error"),
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/notices`);
  await user.click(await screen.findByRole("button", { name: "New notice" }));
  const dialog = within(screen.getByRole("dialog"));
  const box = await dialog.findByRole("checkbox", { name: "A" });
  expect(dialog.queryByRole("checkbox", { name: "B" })).not.toBeInTheDocument();
  expect(dialog.queryByLabelText("Who is it for")).not.toBeInTheDocument();
  await user.type(dialog.getByLabelText("Title"), "Lift repair");
  await user.type(dialog.getByLabelText("Message"), "Use the stairs today.");
  const post = dialog.getByRole("button", { name: "Post notice" });
  await user.click(post);
  expect(await dialog.findByText("Choose at least one block.")).toBeVisible();
  await user.click(box);
  await user.click(post);
  await dialog.findByText("Something went wrong. Try again.");
  await user.click(post);
  const posts = sent.filter((s) => s.method === "POST" && s.path === `${S}/notices`);
  expect(posts).toHaveLength(2);
  expect(posts[0]?.body).toMatchObject({ title: "Lift repair", block_ids: ["ba"] });
  expect(posts[1]?.body).toEqual(posts[0]?.body);
});

it("shows who has not read it, and withdraws only after asking", async () => {
  const sent = serve({
    ...base(["manager"]),
    [`GET ${S}/notices`]: { items: [notice], next_before: null },
    [`GET ${S}/notices/n1/readers`]: {
      total: 3,
      read: 2,
      not_read: [{ name: "Tarun", flat: "A-102", has_joined: false }],
    },
    [`POST ${S}/notices/n1/withdraw`]: notice,
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/notices`);
  await user.click(await screen.findByRole("button", { name: "Who has not read it" }));
  expect(await screen.findByText("2 of 3 residents have read it.")).toBeVisible();
  expect(screen.getByText(/A-102: Tarun/)).toHaveTextContent("Has not joined the app");
  await user.click(screen.getByRole("button", { name: "Close" }));
  await user.click(screen.getByRole("button", { name: "Withdraw" }));
  expect(sent.some((s) => s.method === "POST" && s.path.endsWith("/withdraw"))).toBe(false);
  await user.click(within(screen.getByRole("dialog")).getByRole("button", { name: "Withdraw" }));
  expect(sent.some((s) => s.method === "POST" && s.path.endsWith("/withdraw"))).toBe(true);
});
