import { screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";

import { accessFor, pagesFor } from "../shell/menu";
import { openAt } from "./render";
import { base, me, S, serve, SOCIETY } from "./server";

const pages = (value: ReturnType<typeof me>, organizationId: string | null = "o1") =>
  pagesFor(accessFor(value, SOCIETY, organizationId)).map((p) => p.page);

describe("role-based menu", () => {
  it("gives an admin and the builder's owner every page", () => {
    const owner = me([], [{ id: "o1", name: "Builder", role: "owner" }]);
    expect(pages(me(["admin"]))).toHaveLength(16);
    expect(pages(owner)).toHaveLength(16);
    expect(pages(owner, "another-builder")).toEqual([]);
  });

  it("gives a manager no admin pages, a secretary their block's pages, others nothing", () => {
    expect(pages(me(["manager"]))).not.toContain("settings");
    expect(pages(me(["manager"]))).not.toContain("gate-phones");
    expect(pages(me(["secretary"]))).toEqual(["requests", "notices", "chat-reports"]);
    expect(pages(me(["worker"]))).toEqual([]);
    expect(pages(me(["manager"]))).not.toContain("dues");
    expect(pages(me(["treasurer"]))).toEqual([
      "dues",
      "bills",
      "payments",
      "expenses",
      "charges",
    ]);
    expect(pages(me([], [{ id: "o1", name: "Builder", role: "viewer" }]))).toEqual([]);
  });

  it("shows a manager the menu and refuses an admin page opened by its address", async () => {
    serve(base(["manager"]));
    openAt(`/p/${SOCIETY}/settings`);
    expect(await screen.findByText("You cannot open this page.")).toBeVisible();
    const nav = within(screen.getByRole("navigation"));
    expect(nav.getByRole("link", { name: "Gate register" })).toBeVisible();
    expect(nav.queryByRole("link", { name: "Settings" })).not.toBeInTheDocument();
  });

  it("opens a secretary on their block's requests", async () => {
    const sent = serve({
      ...base(["secretary"]),
      [`GET ${S}/categories`]: [],
      [`GET ${S}/requests`]: { items: [] },
    });
    openAt(`/p/${SOCIETY}`);
    expect(await screen.findByRole("region", { name: "Cancelled" })).toBeVisible();
    expect(sent.find((s) => s.path === `${S}/requests`)?.search.get("view")).toBe("block");
    expect(screen.queryByRole("link", { name: "Today" })).not.toBeInTheDocument();
  });

  it("uses the person's language", async () => {
    const hindi = me(["manager"]);
    hindi.user.language = "hi";
    serve({ ...base(["manager"]), "POST /api/auth/session": hindi });
    openAt(`/p/${SOCIETY}/settings`);
    expect(await screen.findByText("आप यह पेज नहीं खोल सकते।")).toBeVisible();
  });
});
