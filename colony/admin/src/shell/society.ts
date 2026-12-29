import { createContext, useContext } from "react";

import type { Schemas } from "../api/types";

export interface SocietyContext {
  society: Schemas["SocietyOut"];
  access: Access;
}

export type Permission =
  | "settings"
  | "admins"
  | "staff"
  | "people"
  | "see_people"
  | "requests"
  | "see_requests"
  | "gate"
  | "gate_entry"
  | "notices"
  | "money";

export interface Access {
  /** In the whole society. */
  can(permission: Permission): boolean;
  /** In the whole society or in some block. */
  canSomewhere(permission: Permission): boolean;
  blocksFor(permission: Permission): string[];
}

export const Society = createContext<SocietyContext | null>(null);

export function useSociety(): SocietyContext {
  const value = useContext(Society);
  if (!value) throw new Error("No property selected");
  return value;
}
