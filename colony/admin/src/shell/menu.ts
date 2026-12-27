import type { Schemas } from "../api/types";
import type { Access } from "./society";

/** The same rules as the backend's access.py. Hiding a page is only for convenience. */
export function accessFor(
  me: Schemas["Me"],
  societyId: string,
  organizationId: string | null,
): Access {
  const links = me.societies.find((s) => s.id === societyId)?.roles ?? [];
  const roles = new Set(links.map((r) => r.role));
  const owner = me.organizations.some((o) => o.id === organizationId && o.role === "owner");
  const isAdmin = owner || roles.has("admin");
  const canEditMoney = roles.has("admin") || roles.has("treasurer");
  return {
    isAdmin,
    isOffice: isAdmin || roles.has("manager"),
    isSecretary: roles.has("secretary"),
    canSeeMoney: owner || canEditMoney,
    canEditMoney,
    blockIds: links.flatMap((r) => (r.role === "secretary" && r.block_id ? [r.block_id] : [])),
  };
}

export const PAGES = [
  { page: "today", needs: "office" },
  { page: "requests", needs: "secretary" },
  { page: "notices", needs: "secretary" },
  { page: "chat-reports", needs: "secretary" },
  { page: "gate", needs: "office" },
  { page: "flats", needs: "office" },
  { page: "import", needs: "office" },
  { page: "dues", needs: "money" },
  { page: "bills", needs: "money" },
  { page: "payments", needs: "money" },
  { page: "expenses", needs: "money" },
  { page: "charges", needs: "money" },
  { page: "staff", needs: "office" },
  { page: "daily-help", needs: "office" },
  { page: "gate-phones", needs: "admin" },
  { page: "settings", needs: "admin" },
] as const;

export type PageName = (typeof PAGES)[number]["page"];

export function pagesFor(access: Access) {
  return PAGES.filter(({ needs }) => {
    if (needs === "admin") return access.isAdmin;
    if (needs === "money") return access.canSeeMoney;
    if (needs === "secretary") return access.isOffice || access.isSecretary;
    return access.isOffice;
  });
}

/** For the switcher: where this person has office work. A builder owner has it everywhere. */
export function workSocieties(me: Schemas["Me"]) {
  const builderOwner = me.organizations.some((o) => o.role === "owner");
  return me.societies.filter(
    (s) => builderOwner || s.roles.some((r) => ["admin", "manager", "treasurer", "secretary"].includes(r.role)),
  );
}
