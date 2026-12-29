import { act, render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import type { Schemas } from "../api/types";
import { App } from "../App";
import { fakeAuth, openAt } from "./render";
import { apiError, base, me, S, serve, SOCIETY, society } from "./server";

const open: Schemas["RequestSummary"] = {
  id: "r1",
  number: 1,
  title: "Tap",
  category: "Plumbing",
  place: "A-101",
  priority: "normal",
  status: "queued",
  waiting_for: null,
  expected_on: null,
  worker_name: null,
  worker_user_id: null,
  flat_id: "f1",
  due_at: "2026-12-29T10:00:00Z",
  is_overdue: false,
  created_at: "2026-12-27T10:00:00Z",
  version: 1,
};

const detail: Schemas["RequestDetail"] = {
  ...open,
  category_id: "plumbing",
  assigned_to_role_id: null,
  raised_by: "Meena",
  raised_by_user_id: "u5",
  description: null,
  rating: null,
  closes_at: null,
  timeline: [],
  allowed: { assign: false, statuses: [], reopen: false, rate: false, comment_internally: true },
};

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

const dues = {
  due_paise: 150000,
  overdue_flats: 0,
  rows: [
    {
      flat_id: "f1",
      flat: "A-101",
      billed_paise: 150000,
      paid_paise: 0,
      due_paise: 150000,
      credit_paise: 0,
      overdue_since: null,
    },
    {
      flat_id: "f2",
      flat: "B-201",
      billed_paise: 0,
      paid_paise: 0,
      due_paise: 0,
      credit_paise: 0,
      overdue_since: null,
    },
  ],
};

it("says who will see a comment", async () => {
  serve({ ...base(["manager"]), [`GET ${S}/requests/r1`]: detail });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/requests/r1`);
  expect(await screen.findByText("Residents can see this.")).toBeVisible();
  await user.click(screen.getByRole("checkbox", { name: /Office note/ }));
  expect(screen.getByText("Only the office and the worker see this.")).toBeVisible();
});

it("puts overdue, then urgent, then the earliest due at the top of the board", async () => {
  const items = [
    { ...open, id: "a", number: 1, title: "Later" },
    { ...open, id: "b", number: 2, title: "Sooner", due_at: "2026-12-28T10:00:00Z" },
    { ...open, id: "c", number: 3, title: "Urgent", priority: "urgent" },
    { ...open, id: "d", number: 4, title: "Late", is_overdue: true },
  ];
  serve({
    ...base(["manager"]),
    [`GET ${S}/categories`]: [],
    [`GET ${S}/requests`]: ({ search }: { search: URLSearchParams }) => ({
      items: search.getAll("status").includes("cancelled") ? [] : items,
      next_before: null,
    }),
  });
  openAt(`/p/${SOCIETY}/requests`);
  const column = await screen.findByRole("region", { name: "New" });
  expect(within(column).getAllByRole("link").map((l) => l.textContent)).toEqual([
    "#4 Late",
    "#3 Urgent",
    "#2 Sooner",
    "#1 Later",
  ]);
  expect(document.title).toBe("Requests – Maneeo Colony");
});

it("starts a dialog in its first field and gives focus back after", async () => {
  serve({ ...base(["manager"]), [`GET ${S}/blocks`]: [], [`GET ${S}/flats`]: [] });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/flats`);
  const add = await screen.findByRole("button", { name: "Add block" });
  await user.click(add);
  expect(screen.getByLabelText("Name")).toHaveFocus();
  await user.keyboard("{Escape}");
  expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
  expect(add).toHaveFocus();
});

it("asks before throwing away what was typed", async () => {
  serve({ ...base(["manager"]), [`GET ${S}/blocks`]: [], [`GET ${S}/flats`]: [] });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/flats`);
  await user.click(await screen.findByRole("button", { name: "Add block" }));
  await user.type(screen.getByLabelText("Name"), "C");
  await user.keyboard("{Escape}");
  expect(screen.getByText("Discard what you typed?")).toBeVisible();
  expect(screen.getByRole("button", { name: "Keep editing" })).toHaveFocus();
  await user.click(screen.getByRole("button", { name: "Keep editing" }));
  expect(screen.getByLabelText("Name")).toHaveValue("C");
  await user.click(screen.getByRole("button", { name: "Close" }));
  await user.click(screen.getByRole("button", { name: "Discard" }));
  expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
});

it("warns about a payment above the dues and can fill in the dues", async () => {
  serve({
    ...base(["accountant"]),
    [`GET ${S}/billing/payments`]: { items: [] },
    [`GET ${S}/billing/dues`]: dues,
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/payments`);
  await user.click(await screen.findByRole("button", { name: "Record a payment" }));
  const dialog = within(screen.getByRole("dialog"));
  await user.selectOptions(await dialog.findByLabelText("Flat"), "f1");
  const amount = dialog.getByLabelText("Amount (₹)");
  await user.type(amount, "99999");
  expect(dialog.getByText("₹98,499 more than is due. The extra is kept as advance.")).toBeVisible();
  await user.click(dialog.getByRole("button", { name: "Fill ₹1,500" }));
  expect(amount).toHaveValue("1500");
  expect(dialog.queryByText(/more than is due/)).not.toBeInTheDocument();
});

// Skipped while the daily help page is left out of the website.
it.skip("stops a gate code only after asking", async () => {
  const sent = serve({
    ...base(["manager"]),
    [`GET ${S}/flats`]: [],
    [`GET ${S}/daily-help`]: [help],
    [`PATCH ${S}/daily-help/g1`]: help,
  });
  const patches = () => sent.filter((s) => s.method === "PATCH");
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/daily-help`);
  await user.click(await screen.findByRole("button", { name: "Stop gate code: Sunita" }));
  expect(patches()).toHaveLength(0);
  const dialog = within(screen.getByRole("dialog"));
  expect(dialog.getByRole("button", { name: "Cancel" })).toHaveFocus();
  await user.click(dialog.getByRole("button", { name: "Stop gate code" }));
  await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
  expect(patches()[0]?.body).toEqual({ is_active: false });
  expect(await screen.findByText("Gate code stopped.")).toBeVisible();
});

it("keeps the dues filters when coming back from a flat", async () => {
  serve({
    ...base(["accountant"]),
    [`GET ${S}/billing/dues`]: dues,
    [`GET ${S}/billing/flats/f1`]: {
      flat_id: "f1",
      flat: "A-101",
      due_paise: 150000,
      credit_paise: 0,
      bills: [],
      payments: [],
    },
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/dues`);
  await user.click(await screen.findByRole("checkbox", { name: "Only flats that owe money" }));
  await waitFor(() => expect(screen.queryByRole("link", { name: "B-201" })).not.toBeInTheDocument());
  await user.click(screen.getByRole("link", { name: "A-101" }));
  await screen.findByRole("heading", { name: "Flat A-101" });
  await user.click(screen.getByRole("link", { name: "Back to the list" }));
  expect(await screen.findByRole("checkbox", { name: "Only flats that owe money" })).toBeChecked();
  expect(screen.queryByRole("link", { name: "B-201" })).not.toBeInTheDocument();
});

it("has a way out of an address that does not exist", async () => {
  serve(base(["manager"]));
  openAt(`/p/${SOCIETY}/nothing-here`);
  expect(await screen.findByRole("heading", { name: "This page does not exist." })).toBeVisible();
  expect(screen.getByRole("link", { name: "Go to the start page" })).toBeVisible();
});

it("offers a way back, not another try, for a person who is not there", async () => {
  serve(base(["manager"]));
  openAt(`/p/${SOCIETY}/people/gone`);
  expect(await screen.findByRole("link", { name: "Go to the start page" })).toBeVisible();
  expect(screen.queryByRole("button", { name: "Try again" })).not.toBeInTheDocument();
});

it("puts the keyboard on the heading of the page a link opened", async () => {
  serve({
    ...base(["accountant"]),
    [`GET ${S}/billing/dues`]: dues,
    [`GET ${S}/billing/payments`]: { items: [] },
    [`GET ${S}/billing/flats/f1`]: {
      flat_id: "f1",
      flat: "A-101",
      due_paise: 150000,
      credit_paise: 0,
      bills: [],
      payments: [],
    },
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/dues`);
  await user.click(await screen.findByRole("link", { name: "A-101" }));
  await waitFor(() => expect(screen.getByRole("heading", { name: "Flat A-101" })).toHaveFocus());
  await user.click(screen.getByRole("link", { name: "Payments" }));
  await waitFor(() => expect(screen.getByRole("heading", { level: 1, name: "Payments" })).toHaveFocus());
});

it("offers and takes only the limits the server has", async () => {
  const sent = serve({
    ...base(["admin"]),
    [`GET ${S}/categories`]: [],
    [`GET ${S}/gates`]: [],
    [`PATCH ${S}`]: society,
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/settings`);
  const seconds = await screen.findByLabelText("Seconds before the guard can phone the flat");
  expect(seconds).toHaveAccessibleDescription("20 to 300.");
  const save = () => user.click(screen.getByRole("button", { name: "Save" }));
  await user.clear(seconds);
  await user.type(seconds, "301");
  await save();
  expect(await screen.findByText("Enter a number from 20 to 300.")).toBeVisible();
  expect(sent.some((s) => s.method === "PATCH")).toBe(false);
  await user.clear(seconds);
  await user.type(seconds, "300");
  await save();
  await waitFor(() => expect(sent.some((s) => s.method === "PATCH")).toBe(true));
});

it("lists gates, adds one, and shows a plain error when the name is taken", async () => {
  let gates: Schemas["GateOut"][] = [{ id: "g1", name: "Main Gate", is_active: true }];
  const sent = serve({
    ...base(["admin"]),
    [`GET ${S}/categories`]: [],
    [`GET ${S}/gates`]: () => gates,
    [`POST ${S}/gates`]: ({ body }: { body: { name: string } }) => {
      if (gates.some((g) => g.name === body.name)) {
        return apiError(409, "gate_name_taken", "A gate with this name already exists");
      }
      const created = { id: "g2", name: body.name, is_active: true };
      gates = [...gates, created];
      return created;
    },
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/settings`);
  expect(await screen.findByText("Main Gate")).toBeVisible();

  const input = screen.getByLabelText("Gate name");
  await user.type(input, "Main Gate");
  await user.click(screen.getByRole("button", { name: "Add gate" }));
  expect(await screen.findByText("A gate with this name already exists.")).toBeVisible();

  await user.clear(input);
  await user.type(input, "Back Gate");
  await user.click(screen.getByRole("button", { name: "Add gate" }));
  expect(await screen.findByText("Back Gate")).toBeVisible();
  expect(sent.filter((s) => s.method === "POST" && s.path === `${S}/gates`).map((s) => s.body)).toEqual([
    { name: "Main Gate" },
    { name: "Back Gate" },
  ]);
});

/** Picks Hindi on the login page, then logs in. */
async function loginInHindi(patched: unknown) {
  const sent = serve({ ...base(["manager"]), "PATCH /api/me": patched });
  let change: (loggedIn: boolean) => void = () => {};
  const auth = {
    ...fakeAuth,
    watch: (onChange: (loggedIn: boolean) => void) => {
      change = onChange;
      onChange(false);
      return () => {};
    },
  };
  render(<App auth={auth} />);
  await userEvent.click(await screen.findByRole("button", { name: "हिन्दी" }));
  act(() => change(true));
  await screen.findByRole("navigation");
  return sent.filter((s) => s.method === "PATCH");
}

it("keeps the language chosen on the login page", async () => {
  const found = me(["manager"]);
  const patches = await loginInHindi({ ...found, user: { ...found.user, language: "hi" } });
  expect(patches.map((s) => s.body)).toEqual([{ language: "hi" }]);
  expect(document.documentElement.lang).toBe("hi");
});

it("lets people in when their language cannot be saved", async () => {
  expect(await loginInHindi(apiError(500, "internal"))).toHaveLength(1);
});
