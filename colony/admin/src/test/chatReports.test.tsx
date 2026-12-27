import { screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import { openAt } from "./render";
import { base, S, serve, SOCIETY } from "./server";

it("shows a reported message and removes it", async () => {
  let open = [
    {
      message_id: "m1",
      channel_id: "c1",
      kind: "block",
      block: "A",
      sender_id: "u2",
      sender: "Omkar",
      body: "Bad words",
      photo: null,
      sent_at: "2026-12-27T06:00:00Z",
      reasons: ["Rude", "Rude"],
    },
  ];
  const sent = serve({
    ...base(["secretary"]),
    [`GET ${S}/chat/reports`]: () => open,
    [`POST ${S}/chat/reports/m1/resolve`]: () => {
      open = [];
      return null;
    },
  });
  openAt(`/p/${SOCIETY}/chat-reports`);
  expect(await screen.findByText("Bad words")).toBeVisible();
  expect(screen.getByText("Reported as: Rude")).toBeVisible();
  await userEvent.setup().click(screen.getByRole("button", { name: "Remove message" }));
  expect(await screen.findByText("No reports waiting.")).toBeVisible();
  expect(sent.find((s) => s.path.endsWith("/resolve"))?.body).toEqual({ resolution: "removed" });
});
