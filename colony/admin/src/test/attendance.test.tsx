import { screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import type { Schemas } from "../api/types";
import { openAt } from "./render";
import { base, S, serve, SOCIETY } from "./server";

const row: Schemas["AttendanceRow"] = {
  role_id: "w1",
  user_id: "u2",
  name: "Suresh",
  role: "worker",
  came_at: "2026-01-05T03:30:12Z",
  left_at: null,
  note: "Gate duty",
  marked_by: null,
};
// The signed-in manager.
const own: Schemas["AttendanceRow"] = { ...row, role_id: "m-manager", user_id: "u1", name: "Asha" };

it("keeps the time they came and the note when marking that they left", async () => {
  const sent = serve({
    ...base(["manager"]),
    [`GET ${S}/attendance`]: [row, own],
    [`PUT ${S}/attendance/w1/${new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Kolkata" }).format()}`]:
      row,
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/attendance`);
  await user.click(await screen.findByRole("button", { name: "Mark left Suresh" }));
  await waitFor(() => expect(sent.some((s) => s.method === "PUT")).toBe(true));
  expect(sent.find((s) => s.method === "PUT")?.body).toEqual({
    came_at: row.came_at,
    left_at: expect.stringMatching(/Z$/) as string,
    note: "Gate duty",
  });
});

it("gives no buttons on the person's own row", async () => {
  serve({ ...base(["manager"]), [`GET ${S}/attendance`]: [own] });
  openAt(`/p/${SOCIETY}/attendance`);
  expect(await screen.findByRole("link", { name: "Asha" })).toBeVisible();
  expect(screen.queryByRole("button", { name: /^Edit/ })).not.toBeInTheDocument();
  expect(screen.queryByRole("button", { name: /Mark left/ })).not.toBeInTheDocument();
});
