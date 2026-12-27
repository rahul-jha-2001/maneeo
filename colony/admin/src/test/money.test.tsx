import { screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import { positiveMoney, rupees, toPaise } from "../ui/money";
import { openAt } from "./render";
import { apiError, base, me, S, serve, SOCIETY } from "./server";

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
    ...base(["treasurer"]),
    [`GET ${B}/dues`]: dues,
    [`POST ${B}/payments`]: () =>
      ++tries === 1
        ? apiError(503, "server_error")
        : { receipt_number: 7, flat: "A-101", amount_paise: 250050 },
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}`);
  await user.click(await screen.findByRole("button", { name: "Record a payment" }));
  const dialog = within(screen.getByRole("dialog"));
  await user.selectOptions(await dialog.findByLabelText("Flat"), "f1");
  await user.type(dialog.getByLabelText("Amount (₹)"), "2,500.50");
  await user.selectOptions(dialog.getByLabelText("Paid by"), "upi");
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
    [`POST ${B}/months/preview`]: { bills: [bill], problems: [], total_paise: 250000 },
    [`POST ${B}/months`]: [],
  });
  const published = () => sent.filter((s) => s.method === "POST" && s.path === `${B}/months`);
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/bills`);
  await user.click(await screen.findByRole("button", { name: "Make this month's bills" }));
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

it("cannot publish while a flat has no area", async () => {
  serve({
    ...base(["admin"]),
    [`GET ${B}/months`]: [],
    [`POST ${B}/months/preview`]: {
      bills: [bill],
      problems: [{ flat_id: "f2", flat: "B-201", code: "no_area", charge: "Maintenance" }],
      total_paise: 250000,
    },
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/bills`);
  await user.click(await screen.findByRole("button", { name: "Make this month's bills" }));
  await user.click(screen.getByRole("button", { name: "Look at the bills" }));
  expect(await screen.findByText(/B-201 has no area/)).toBeVisible();
  expect(screen.queryByRole("button", { name: "Publish bills" })).not.toBeInTheDocument();
});

it("lets the builder's owner look but not touch", async () => {
  const owner = me([], [{ id: "o1", name: "Builder", role: "owner" }]);
  serve({
    ...base([]),
    "POST /api/auth/session": owner,
    "GET /api/me": owner,
    [`GET ${B}/dues`]: dues,
  });
  openAt(`/p/${SOCIETY}/dues`);
  expect(await screen.findByRole("link", { name: "A-101" })).toBeVisible();
  expect(screen.queryByRole("button", { name: "Record a payment" })).not.toBeInTheDocument();
});
