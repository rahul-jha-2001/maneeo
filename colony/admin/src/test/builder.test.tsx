import { screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import { openAt } from "./render";
import { apiError, base, me, serve } from "./server";

const numbers = {
  society_id: "s1",
  name: "Green Park",
  city: "Pune",
  flats: 40,
  flats_on_app: 31,
  entries_today: 12,
  flagged_today: 1,
  open_requests: 5,
  overdue_requests: 2,
  due_paise: 1234500,
  overdue_flats: 4,
  collected_this_month_paise: 900000,
};

const builder = (role: "owner" | "viewer") => {
  const person = me([], [{ id: "o1", name: "Shree Builders", role }]);
  return {
    ...base([]),
    "POST /api/auth/session": person,
    "GET /api/me": person,
    "GET /api/organizations/o1/dashboard": [numbers],
  };
};

it("hands over only with the name typed, and explains a refusal", async () => {
  const sent = serve({
    ...builder("owner"),
    "POST /api/societies/s1/handover": () => apiError(409, "admin_not_joined"),
  });
  const user = userEvent.setup();
  openAt("/builder");
  expect(await screen.findByText("31 of 40")).toBeVisible();
  expect(screen.getByRole("link", { name: "₹12,345" })).toBeVisible();
  await user.click(screen.getByRole("button", { name: "Hand over" }));
  const dialog = within(screen.getByRole("dialog"));
  await user.type(dialog.getByLabelText("Name of the residents' admin"), "Omkar");
  await user.type(dialog.getByLabelText("Phone number"), "98111 11111");
  await user.click(dialog.getByRole("button", { name: "Hand over" }));
  const posts = () => sent.filter((s) => s.path.endsWith("/handover"));
  expect(posts()).toHaveLength(0);
  await user.type(dialog.getByLabelText("Type Green Park to confirm"), "Green Park");
  await user.click(dialog.getByRole("button", { name: "Hand over" }));
  expect(await dialog.findByText(/has not logged in to the app yet/)).toBeVisible();
  expect(posts()[0]?.body).toEqual({
    admin_name: "Omkar",
    admin_phone: "+919811111111",
    confirm_name: "Green Park",
  });
});

it("shows a viewer the numbers without links or buttons", async () => {
  serve(builder("viewer"));
  openAt("/builder");
  expect(await screen.findByText("₹12,345")).toBeVisible();
  expect(screen.queryByRole("link", { name: "Green Park" })).not.toBeInTheDocument();
  expect(screen.queryByRole("button", { name: "Hand over" })).not.toBeInTheDocument();
});
