import { screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";

import { accessFor, pagesFor } from "../shell/menu";
import { openAt } from "./render";
import { base, me, S, serve, SOCIETY } from "./server";

const access = (value: ReturnType<typeof me>) => accessFor(value, SOCIETY);
const pages = (value: ReturnType<typeof me>) => pagesFor(access(value)).map((p) => p.page);
const MONEY = ["charges", "bills", "payments", "dues"];

describe("menu by permission", () => {
  it("gives each role its pages", () => {
    expect(pages(me(["admin"]))).toHaveLength(12);
    expect(pages(me(["manager"]))).toEqual([
      "requests",
      "notices",
      "gate",
      "flats",
      "import",
      "staff",
      "attendance",
    ]);
    expect(pages(me(["accountant"]))).toEqual(["flats", ...MONEY]);
    expect(pages(me(["worker"]))).toEqual([]);
    expect(pages(me(["guard"]))).toEqual([]);
    expect(pages(me([]))).toEqual([]);
  });

  it("has no parking or daily help for now", async () => {
    serve(base(["admin"]));
    openAt(`/p/${SOCIETY}/parking`);
    expect(await screen.findByRole("heading", { name: "This page does not exist." })).toBeVisible();
    expect(screen.queryByRole("link", { name: "Parking" })).not.toBeInTheDocument();
    expect(screen.queryByRole("link", { name: "Daily help" })).not.toBeInTheDocument();
  });

  it("has no gate-phones page and gives guards no pages on the website", async () => {
    serve(base(["admin"]));
    openAt(`/p/${SOCIETY}/gate-phones`);
    expect(await screen.findByRole("heading", { name: "This page does not exist." })).toBeVisible();
    expect(screen.queryByRole("link", { name: "Gate phones" })).not.toBeInTheDocument();

    serve(base(["guard"]));
    openAt(`/p/${SOCIETY}`);
    expect(await screen.findByText("This website is for the office. Use the phone app.")).toBeVisible();
  });

  it("limits a secretary to their block", () => {
    const secretary = access(me(["secretary"]));
    expect(pages(me(["secretary"]))).toEqual(["requests", "notices"]);
    expect(secretary.can("notices")).toBe(false);
    expect(secretary.blocksFor("notices")).toEqual(["ba"]);
    expect(secretary.blocksFor("money")).toEqual([]);
  });

  it("starts an accountant on the money, not the flats", async () => {
    serve({ ...base(["accountant"]), [`GET ${S}/billing/charges`]: [] });
    openAt(`/p/${SOCIETY}`);
    expect(await screen.findByRole("navigation", { name: "Money" })).toBeVisible();
    expect(window.location.pathname).toBe(`/p/${SOCIETY}/charges`);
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
  });

  it("uses the person's language", async () => {
    const hindi = me(["manager"]);
    hindi.user.language = "hi";
    serve({ ...base(["manager"]), "POST /api/auth/session": hindi });
    openAt(`/p/${SOCIETY}/settings`);
    expect(await screen.findByText("आप यह पेज नहीं खोल सकते।")).toBeVisible();
  });
});
