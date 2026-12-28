import { screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import { positiveMoney, rupees, toPaise } from "../ui/money";
import { openAt } from "./render";
import { apiError, base, S, serve, SOCIETY } from "./server";

const B = `${S}/billing`;
const row = {
  flat_id: "f1",
  flat: "A-101",
  billed_paise: 250050,
  paid_paise: 0,
  due_paise: 250050,
  credit_paise: 0,
  overdue_since: "2026-12-10",
};
const dues = { due_paise: 250050, overdue_flats: 1, rows: [row] };
const bill = {
  flat_id: "f1",
  flat: "A-101",
  billed_to: "Omkar",
  total_paise: 250000,
  lines: [
    { label: "Maintenance", kind: "charge", quantity: 1000, rate_paise: 250, amount_paise: 250000 },
  ],
};

const charge = {
  id: "c1",
  name: "Maintenance",
  basis: "per_flat",
  rate_paise: 250000,
  is_active: true,
  flats: [],
};

const flats = [
  { flat_id: "f1", flat: "A-101", block_id: "a", block: "A" },
  { flat_id: "f2", flat: "A-102", block_id: "a", block: "A" },
  { flat_id: "f3", flat: "B-201", block_id: "b", block: "B" },
];

it("turns typed rupees into exact paise", () => {
  expect([toPaise("2,500"), toPaise("₹ 19.99"), toPaise("0.5"), toPaise("1.10")]).toEqual([
    250000, 1999, 50, 110,
  ]);
  for (const bad of ["", "0", "-5", "1.234", "abc", "1e5", "99999999"]) {
    expect(positiveMoney.safeParse(bad).success, bad).toBe(false);
  }
  expect(rupees(12345650)).toBe("₹1,23,456.50");
});

it("records a payment once even when the first reply is lost", async () => {
  let tries = 0;
  const sent = serve({
    ...base(["accountant"]),
    [`GET ${B}/charges`]: [charge],
    [`GET ${B}/flats`]: flats,
    [`GET ${B}/settings`]: { late_fee_paise: 0, how_to_pay: null },
    [`GET ${B}/payments`]: { items: [] },
    [`GET ${B}/dues`]: dues,
    [`POST ${B}/payments`]: () =>
      ++tries === 1
        ? apiError(503, "server_error")
        : { receipt_number: 7, flat: "A-101", amount_paise: 250050 },
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}`);
  // The money pages are one menu entry with tabs, in the order the work is done.
  const tabs = within(await screen.findByRole("navigation", { name: "Money" }));
  expect(tabs.getAllByRole("link").map((l) => l.textContent)).toEqual([
    "Charges",
    "Bills",
    "Payments",
    "Dues",
  ]);
  await user.click(tabs.getByRole("link", { name: "Payments" }));
  await user.click(await screen.findByRole("button", { name: "Record a payment" }));
  const dialog = within(screen.getByRole("dialog"));
  await user.selectOptions(await dialog.findByLabelText("Flat"), "f1");
  await user.type(dialog.getByLabelText("Amount (₹)"), "2,500.50");
  await user.selectOptions(dialog.getByLabelText("Payment method"), "upi");
  const save = dialog.getByRole("button", { name: "Record a payment" });
  await user.click(save);
  expect(await dialog.findByText("Fill this in.")).toBeVisible();
  expect(tries).toBe(0);
  await user.type(dialog.getByLabelText("UTR or cheque number"), "UTR9");
  await user.click(save);
  await dialog.findByText("Something went wrong. Try again.");
  await user.click(save);
  expect(await screen.findByText(/Receipt 7: ₹2,500.50 from flat A-101/)).toBeVisible();
  const posts = sent.filter((s) => s.method === "POST" && s.path === `${B}/payments`);
  expect(posts[0]?.body).toMatchObject({ amount_paise: 250050, method: "upi", reference: "UTR9" });
  expect(posts[1]?.body).toEqual(posts[0]?.body);
});

it("publishes only what was looked at, after asking", async () => {
  const sent = serve({
    ...base(["admin"]),
    [`GET ${B}/months`]: [],
    [`GET ${B}/schedules`]: [],
    [`GET ${B}/charges`]: [charge],
    [`GET ${B}/flats`]: flats,
    [`POST ${B}/months/preview`]: { bills: [bill], problems: [], total_paise: 250000 },
    [`POST ${B}/months`]: [],
  });
  const published = () => sent.filter((s) => s.method === "POST" && s.path === `${B}/months`);
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/bills`);
  await user.click(await screen.findByRole("button", { name: "Create a bill" }));
  await user.click(await screen.findByRole("checkbox", { name: /Maintenance/ }));
  await user.click(screen.getByRole("button", { name: "Look at the bills" }));
  expect(await screen.findByText("Bills: 1. Total: ₹2,500.")).toBeVisible();
  await user.click(screen.getByRole("button", { name: "Publish bills" }));
  expect(published()).toHaveLength(0);
  await user.click(
    within(screen.getByRole("dialog")).getByRole("button", { name: "Publish bills" }),
  );
  const asked = sent.find((s) => s.path === `${B}/months/preview`)?.body;
  expect(published()[0]?.body).toEqual({ ...(asked as object), expected_total_paise: 250000 });
});

it("starts a bill that goes out every month", async () => {
  const sent = serve({
    ...base(["admin"]),
    [`GET ${B}/months`]: [],
    [`GET ${B}/schedules`]: [],
    [`GET ${B}/charges`]: [charge],
    [`GET ${B}/flats`]: flats,
    [`POST ${B}/schedules/preview`]: { bills: [bill], problems: [], total_paise: 250000 },
    [`POST ${B}/schedules`]: [],
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/bills`);
  await user.click(await screen.findByRole("button", { name: "Create a bill" }));
  await user.selectOptions(await screen.findByLabelText("How often?"), "monthly");
  await user.click(screen.getByRole("button", { name: "Look at the bills" }));
  expect(await screen.findByText("Choose at least one charge.")).toBeVisible();
  await user.click(screen.getByRole("checkbox", { name: /Maintenance/ }));
  await user.selectOptions(screen.getByLabelText("Bills go out on day"), "15");
  await user.click(screen.getByRole("button", { name: "Look at the bills" }));
  expect(await screen.findByText(/on or after the day bills go out/)).toBeVisible();
  await user.selectOptions(screen.getByLabelText("Last day to pay"), "20");
  await user.click(screen.getByRole("button", { name: "Look at the bills" }));
  await user.click(await screen.findByRole("button", { name: "Start monthly bills" }));
  await user.click(
    within(screen.getByRole("dialog")).getByRole("button", { name: "Start monthly bills" }),
  );
  const saved = sent.find((s) => s.method === "POST" && s.path === `${B}/schedules`)?.body;
  expect(saved).toMatchObject({
    charge_ids: ["c1"],
    issue_day: 15,
    due_day: 20,
    expected_total_paise: 250000,
  });
});

it("cannot publish while a flat has no area", async () => {
  serve({
    ...base(["admin"]),
    [`GET ${B}/months`]: [],
    [`GET ${B}/schedules`]: [],
    [`GET ${B}/charges`]: [charge],
    [`GET ${B}/flats`]: flats,
    [`POST ${B}/months/preview`]: {
      bills: [bill],
      problems: [{ flat_id: "f2", flat: "B-201", code: "no_area", charge: "Maintenance" }],
      total_paise: 250000,
    },
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/bills`);
  await user.click(await screen.findByRole("button", { name: "Create a bill" }));
  await user.click(await screen.findByRole("checkbox", { name: /Maintenance/ }));
  await user.click(screen.getByRole("button", { name: "Look at the bills" }));
  expect(await screen.findByText(/B-201 has no area/)).toBeVisible();
  expect(screen.queryByRole("button", { name: "Publish bills" })).not.toBeInTheDocument();
});

it("keeps money from a manager", async () => {
  serve({ ...base(["manager"]), [`GET ${B}/dues`]: dues });
  openAt(`/p/${SOCIETY}/dues`);
  expect(await screen.findByText("You cannot open this page.")).toBeVisible();
});

it("bills a block with one flat left out and another added", async () => {
  const sent = serve({
    ...base(["admin"]),
    [`GET ${B}/months`]: [],
    [`GET ${B}/schedules`]: [],
    [`GET ${B}/charges`]: [charge],
    [`GET ${B}/flats`]: flats,
    [`POST ${B}/months/preview`]: { bills: [bill], problems: [], total_paise: 250000 },
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/bills`);
  await user.click(await screen.findByRole("button", { name: "Create a bill" }));
  await user.click(await screen.findByRole("checkbox", { name: /Maintenance/ }));
  await user.click(await screen.findByRole("radio", { name: "Blocks" }));
  await user.click(screen.getByRole("button", { name: "Look at the bills" }));
  expect(await screen.findByText("Choose at least one block or flat.")).toBeVisible();
  await user.click(screen.getByRole("checkbox", { name: "Block A" }));
  expect(screen.getByText("Flats chosen: 2 of 3")).toBeVisible();
  await user.click(screen.getByText("Include or exclude single flats"));
  await user.click(screen.getByRole("checkbox", { name: "A-102" }));
  await user.click(screen.getByRole("checkbox", { name: "B-201" }));
  await user.click(screen.getByRole("button", { name: "Look at the bills" }));
  await screen.findByText("Bills: 1. Total: ₹2,500.");
  expect(sent.find((s) => s.path === `${B}/months/preview`)?.body).toMatchObject({
    who: { scope: "blocks", block_ids: ["a"], flat_ids: ["f3"], excluded_flat_ids: ["f2"] },
  });
});

it("includes and excludes a flat after the bills are sent", async () => {
  const run = {
    id: "r1",
    charges: ["Maintenance"],
    is_recurring: false,
    month: "2026-12-01",
    due_on: "2026-12-31",
    bills: 1,
    total_paise: 250000,
    paid_paise: 0,
  };
  const sentBill = { id: "b1", flat_id: "f1", flat: "A-101", number: 4, total_paise: 250000, paid_paise: 0 };
  const sent = serve({
    ...base(["admin"]),
    [`GET ${B}/months`]: [run],
    [`GET ${B}/schedules`]: [],
    [`GET ${B}/flats`]: flats,
    [`GET ${B}/months/r1/bills`]: [sentBill],
    [`POST ${B}/months/r1/bills`]: {},
    [`POST ${B}/bills/b1/cancel`]: {},
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/bills`);
  await user.click(await screen.findByRole("button", { name: /Change flats for/ }));
  const pick = await screen.findByLabelText("Include another flat");
  expect(within(pick).queryByRole("option", { name: "A-101" })).not.toBeInTheDocument();
  await user.selectOptions(pick, "f3");
  await user.click(screen.getByRole("button", { name: "Include and send bill" }));
  await user.click(await screen.findByRole("button", { name: "Exclude A-101" }));
  await user.type(screen.getByLabelText("Reason"), "Empty flat");
  await user.click(screen.getByRole("button", { name: "Exclude" }));
  await screen.findByRole("button", { name: "Exclude A-101" });
  const posts = sent.filter((s) => s.method === "POST").map((s) => [s.path, s.body]);
  expect(posts).toContainEqual([`${B}/months/r1/bills`, { flat_id: "f3" }]);
  expect(posts).toContainEqual([`${B}/bills/b1/cancel`, { reason: "Empty flat" }]);
});

it("shows which bill a payment paid", async () => {
  const payment = {
    id: "p1",
    receipt_number: 7,
    flat_id: "f1",
    flat: "A-101",
    method: "cash",
    amount_paise: 50000,
    reference: null,
    received_on: "2026-12-05",
    recorded_by: "Asha",
    reversed_at: null,
    reversal_reason: null,
    bills: [{ bill_id: "b1", number: 12, amount_paise: 50000 }],
  };
  serve({ ...base(["accountant"]), [`GET ${B}/payments`]: { items: [payment] } });
  openAt(`/p/${SOCIETY}/payments`);
  expect(await screen.findByText("Bill 12: ₹500")).toBeVisible();
});
