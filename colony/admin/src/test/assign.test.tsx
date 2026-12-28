import { screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";

import type { Schemas } from "../api/types";
import { openAt } from "./render";
import { apiError, base, S, serve, SOCIETY } from "./server";

const request: Schemas["RequestDetail"] = {
  id: "r1",
  number: 142,
  title: "Kitchen tap leaking",
  category: "Plumbing",
  category_id: "plumbing",
  place: "B-203",
  priority: "normal",
  status: "queued",
  waiting_for: null,
  expected_on: null,
  worker_name: null,
  worker_user_id: null,
  due_at: "2026-12-28T10:00:00Z",
  is_overdue: false,
  created_at: "2026-12-27T10:00:00Z",
  version: 3,
  flat_id: "f1",
  assigned_to_role_id: null,
  raised_by: "Meena",
  raised_by_user_id: "u5",
  description: "Under the sink",
  rating: null,
  closes_at: null,
  timeline: [],
  allowed: {
    assign: true,
    statuses: ["cancelled"],
    reopen: false,
    rate: false,
    comment_internally: true,
  },
};

const workers: Schemas["WorkerOut"][] = [
  { role_id: "w1", user_id: "u11", name: "Lift man", category_ids: ["lift"], open_jobs: 0 },
  { role_id: "w2", user_id: "u12", name: "Suresh", category_ids: ["plumbing"], open_jobs: 2 },
];

async function assignSuresh(reply: unknown, current: () => Schemas["RequestDetail"]) {
  const sent = serve({
    ...base(["manager"]),
    [`GET ${S}/requests/r1`]: current,
    [`GET ${S}/workers`]: workers,
    [`POST ${S}/requests/r1/assign`]: reply,
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/requests/r1`);
  await screen.findByRole("option", { name: "Suresh, 2 open jobs" });
  await user.selectOptions(screen.getByLabelText("Worker"), "w2");
  await user.click(screen.getByRole("button", { name: "Assign worker" }));
  return sent;
}

describe("assign flow", () => {
  it("sends the worker with the version that was on screen", async () => {
    let now = request;
    const assigned = { ...request, status: "assigned", worker_name: "Suresh", version: 4 } as const;
    const sent = await assignSuresh(
      () => (now = { ...assigned, assigned_to_role_id: "w2" }),
      () => now,
    );
    expect(await screen.findByRole("button", { name: "Change worker" })).toBeInTheDocument();
    expect(sent.find((s) => s.method === "POST" && s.path.endsWith("/assign"))?.body).toEqual({
      version: 3,
      role_id: "w2",
      note: null,
    });
  });

  it("says when someone else changed it, and shows the latest", async () => {
    let now = request;
    await assignSuresh(
      () => {
        now = { ...request, title: "Tap and sink", version: 4 };
        return apiError(409, "request_changed");
      },
      () => now,
    );
    expect(await screen.findByText(/Someone else changed this request/)).toBeVisible();
    expect(await screen.findByRole("heading", { name: "#142 Tap and sink" })).toBeVisible();
  });

  it("keeps the message when the newer version takes the form away", async () => {
    let now = request;
    serve({
      ...base(["manager"]),
      [`GET ${S}/requests/r1`]: () => now,
      [`GET ${S}/workers`]: workers,
      [`POST ${S}/requests/r1/status`]: () => {
        now = { ...request, version: 4, allowed: { ...request.allowed, statuses: [] } };
        return apiError(409, "request_changed");
      },
    });
    const user = userEvent.setup();
    openAt(`/p/${SOCIETY}/requests/r1`);
    await user.selectOptions(await screen.findByLabelText("New status"), "cancelled");
    await user.click(screen.getByRole("button", { name: "Change status" }));
    expect(await screen.findByText(/Someone else changed this request/)).toBeVisible();
    await waitFor(() =>
      expect(screen.queryByRole("button", { name: "Change status" })).not.toBeInTheDocument(),
    );
    expect(screen.getByText(/Someone else changed this request/)).toBeVisible();
  });

  it("shows only the actions the server allows", async () => {
    serve({
      ...base(["secretary"]),
      [`GET ${S}/requests/r1`]: {
        ...request,
        allowed: {
          assign: false,
          statuses: [],
          reopen: false,
          rate: false,
          comment_internally: false,
        },
      },
    });
    openAt(`/p/${SOCIETY}/requests/r1`);
    expect(await screen.findByRole("button", { name: "Add a comment" })).toBeVisible();
    expect(screen.queryByRole("button", { name: "Assign worker" })).not.toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Change status" })).not.toBeInTheDocument();
    expect(screen.queryByLabelText(/Office note/)).not.toBeInTheDocument();
  });
});
