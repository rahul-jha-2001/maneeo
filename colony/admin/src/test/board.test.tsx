import { screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";

import type { Schemas } from "../api/types";
import { openAt } from "./render";
import { base, S, serve, SOCIETY, type Sent } from "./server";

const cancelled: Schemas["RequestSummary"] = {
  id: "r4",
  number: 4,
  title: "Bedroom fan",
  category: "Electrical",
  place: "A-101",
  priority: "normal",
  status: "cancelled",
  waiting_for: null,
  expected_on: null,
  worker_name: null,
  worker_user_id: null,
  flat_id: "f1",
  due_at: "2026-12-28T10:00:00Z",
  is_overdue: false,
  created_at: "2026-12-27T10:00:00Z",
  version: 2,
};

const open = (next_before: string | null) => {
  serve({
    ...base(["manager"]),
    [`GET ${S}/categories`]: [],
    [`GET ${S}/requests`]: ({ search }: Sent) =>
      search.getAll("status").includes("cancelled")
        ? { items: [cancelled], next_before }
        : { items: [], next_before: null },
  });
  openAt(`/p/${SOCIETY}/requests`);
};

describe("requests board", () => {
  it("shows cancelled requests in their own column, even with nothing open", async () => {
    open(null);
    const column = await screen.findByRole("region", { name: "Cancelled" });
    expect(await within(column).findByRole("link", { name: "#4 Bedroom fan" })).toBeVisible();
    expect(within(column).queryByRole("link", { name: "See all cancelled" })).toBeNull();
    expect(screen.getByRole("region", { name: "New" })).toBeVisible();
  });

  it("links to the full list when there are more than it shows", async () => {
    open("next");
    const link = await screen.findByRole("link", { name: "See all cancelled" });
    expect(link.getAttribute("href")).toMatch(/status=cancelled/);
  });
});
