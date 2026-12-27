import type { Schemas } from "../api/types";
import type { Access, Permission } from "./society";

/** What the roles allow, as in the backend's access.py. Hiding is only for convenience. */
export function accessFor(me: Schemas["Me"], societyId: string): Access {
  const roles = me.societies.find((s) => s.id === societyId)?.roles ?? [];
  const giving = (permission: Permission) =>
    roles.filter((r) => r.permissions.includes(permission));
  return {
    can: (permission) => giving(permission).some((r) => !r.block_id),
    canSomewhere: (permission) => giving(permission).length > 0,
    blocksFor: (permission) =>
      giving(permission).flatMap((r) => (r.block_id ? [r.block_id] : [])),
  };
}

export const PAGES = [
  { page: "requests", needs: "see_requests", inBlock: true },
  { page: "notices", needs: "notices", inBlock: true },
  { page: "gate", needs: "gate" },
  { page: "flats", needs: "see_people" },
  { page: "parking", needs: "see_people" },
  { page: "import", needs: "people" },
  { page: "charges", needs: "money" },
  { page: "bills", needs: "money" },
  { page: "payments", needs: "money" },
  { page: "dues", needs: "money" },
  { page: "staff", needs: "staff" },
  { page: "attendance", needs: "staff" },
  { page: "daily-help", needs: "people" },
  { page: "gate-phones", needs: "settings" },
  { page: "settings", needs: "settings" },
] as const;

export type PageName = (typeof PAGES)[number]["page"];

/** One entry in the menu, with a tab for each of these. */
export const MONEY_PAGES: PageName[] = PAGES.filter((p) => p.needs === "money").map((p) => p.page);

export function pagesFor(access: Access) {
  return PAGES.filter((p) =>
    "inBlock" in p ? access.canSomewhere(p.needs) : access.can(p.needs),
  );
}

export function startPage(access: Access): PageName {
  const first = pagesFor(access)[0]?.page ?? "requests";
  // An accountant sees the flats too, but their work is the money.
  return first === "flats" && access.can("money") ? "charges" : first;
}

/** For the switcher: where this person may open some page. */
export function workSocieties(me: Schemas["Me"]) {
  return me.societies.filter((s) => pagesFor(accessFor(me, s.id)).length > 0);
}
